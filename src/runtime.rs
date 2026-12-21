// The pure flight model of one Iron Jetpacks tier. This file is both the
// standalone Cargo library and the injected `crate::game::ironjetpacks`
// module; it has no game dependency, so the rules are unit-tested without
// staging Horizon.
//
// Upstream: `PlayerTickHandler.onPlayerTick` (26.1 branch), lines 15-100. The
// iron tier's numbers are `ModJetpacks.java:30` (`IRON.setStats(...)`).

/// The flight numbers of one jetpack tier.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Tier {
    /// The tier's component id (`ironjetpacks:<name>`, upstream's
    /// `Jetpack.getId()`), carried by the `ironjetpacks:jetpack_id`
    /// component on the stack.
    pub id: &'static str,
    /// The creative tier (`Jetpack.setCreative()`): burns nothing and
    /// flies on an empty tank, as a creative player does.
    pub creative: bool,
    /// Energy stored at full (`capacity`, FE).
    pub capacity: u32,
    /// Energy one thrusting tick spends (`usage`, FE/t).
    pub usage: u32,
    /// `speedVert`: the ascent cap in blocks a tick.
    pub speed_vert: f64,
    /// `accelVert`: the per-tick acceleration.
    pub accel_vert: f64,
    /// `speedSide`: the sideways/forward push of one thrusting tick.
    pub speed_side: f64,
    /// `speedHoverAscend`: the hover-mode ascent cap.
    pub speed_hover_ascend: f64,
    /// `speedHoverDescend`: the fast hover fall speed.
    pub speed_hover_descend: f64,
    /// `speedHoverSlow`: the slow hover fall speed.
    pub speed_hover_slow: f64,
    /// `sprintSpeed`: the forward-push multiplier while sprinting
    /// (`PlayerTickHandler.java:70`); sideways flight ignores it.
    pub sprint_speed: f64,
    /// `sprintSpeedVert`: the ascent multiplier while sprinting.
    pub sprint_speed_vert: f64,
    /// `sprintFuel`: the fuel-usage multiplier while sprinting.
    pub sprint_fuel: f64,
}

/// Iron Jetpacks' iron tier, `ModJetpacks.java:30`:
/// `IRON.setStats(800000, 120, 0.41, 0.12, 0.14, 0.27, 0.25, 0.075, 1.1, 1.05, 2.1)`.
pub const IRON: Tier = Tier {
    id: "ironjetpacks:iron",
    creative: false,
    capacity: 800_000,
    usage: 120,
    speed_vert: 0.41,
    accel_vert: 0.12,
    speed_side: 0.14,
    speed_hover_ascend: 0.27,
    speed_hover_descend: 0.25,
    speed_hover_slow: 0.075,
    sprint_speed: 1.1,
    sprint_speed_vert: 1.05,
    sprint_fuel: 2.1,
};

/// Every upstream tier (`ModJetpacks.java:10-24` declarations,
/// `:27-41` stats, 26.1 branch). `setStats` argument order is
/// (capacity, usage, speedVert, accelVert, speedSide, speedHoverAscend,
/// speedHoverDescend, speedHoverSlow, sprintSpeed, sprintSpeedVert,
/// sprintFuel) — `Jetpack.java:76`. The creative
/// tier's capacity and usage are 0 (`ModJetpacks.java:34`).
pub const TIERS: [Tier; 14] = [
    Tier {
        id: "ironjetpacks:wood",
        creative: false,
        capacity: 20_000,
        usage: 32,
        speed_vert: 0.18,
        accel_vert: 0.10,
        speed_side: 0.06,
        speed_hover_ascend: 0.16,
        speed_hover_descend: 0.25,
        speed_hover_slow: 0.14,
        sprint_speed: 1.0,
        sprint_speed_vert: 1.0,
        sprint_fuel: 1.0,
    },
    Tier {
        id: "ironjetpacks:stone",
        creative: false,
        capacity: 100_000,
        usage: 70,
        speed_vert: 0.25,
        accel_vert: 0.11,
        speed_side: 0.08,
        speed_hover_ascend: 0.18,
        speed_hover_descend: 0.25,
        speed_hover_slow: 0.10,
        sprint_speed: 1.0,
        sprint_speed_vert: 1.0,
        sprint_fuel: 1.0,
    },
    Tier {
        id: "ironjetpacks:copper",
        creative: false,
        capacity: 250_000,
        usage: 85,
        speed_vert: 0.29,
        accel_vert: 0.11,
        speed_side: 0.1,
        speed_hover_ascend: 0.23,
        speed_hover_descend: 0.25,
        speed_hover_slow: 0.092,
        sprint_speed: 1.05,
        sprint_speed_vert: 1.025,
        sprint_fuel: 1.4,
    },
    IRON,
    Tier {
        id: "ironjetpacks:gold",
        creative: false,
        capacity: 10_000_000,
        usage: 300,
        speed_vert: 0.61,
        accel_vert: 0.13,
        speed_side: 0.15,
        speed_hover_ascend: 0.34,
        speed_hover_descend: 0.25,
        speed_hover_slow: 0.03,
        sprint_speed: 1.5,
        sprint_speed_vert: 1.25,
        sprint_fuel: 3.2,
    },
    Tier {
        id: "ironjetpacks:diamond",
        creative: false,
        capacity: 30_000_000,
        usage: 650,
        speed_vert: 0.90,
        accel_vert: 0.15,
        speed_side: 0.19,
        speed_hover_ascend: 0.41,
        speed_hover_descend: 0.25,
        speed_hover_slow: 0.005,
        sprint_speed: 1.8,
        sprint_speed_vert: 1.4,
        sprint_fuel: 3.8,
    },
    Tier {
        id: "ironjetpacks:emerald",
        creative: false,
        capacity: 48_000_000,
        usage: 880,
        speed_vert: 1.03,
        accel_vert: 0.17,
        speed_side: 0.21,
        speed_hover_ascend: 0.45,
        speed_hover_descend: 0.25,
        speed_hover_slow: 0.0,
        sprint_speed: 2.0,
        sprint_speed_vert: 1.5,
        sprint_fuel: 4.0,
    },
    Tier {
        id: "ironjetpacks:creative",
        creative: true,
        capacity: 0,
        usage: 0,
        speed_vert: 1.03,
        accel_vert: 0.17,
        speed_side: 0.21,
        speed_hover_ascend: 0.45,
        speed_hover_descend: 0.25,
        speed_hover_slow: 0.0,
        sprint_speed: 2.0,
        sprint_speed_vert: 1.5,
        sprint_fuel: 0.0,
    },
    Tier {
        id: "ironjetpacks:bronze",
        creative: false,
        capacity: 800_000,
        usage: 120,
        speed_vert: 0.41,
        accel_vert: 0.12,
        speed_side: 0.14,
        speed_hover_ascend: 0.27,
        speed_hover_descend: 0.25,
        speed_hover_slow: 0.075,
        sprint_speed: 1.1,
        sprint_speed_vert: 1.05,
        sprint_fuel: 2.1,
    },
    Tier {
        id: "ironjetpacks:silver",
        creative: false,
        capacity: 1_200_000,
        usage: 150,
        speed_vert: 0.48,
        accel_vert: 0.13,
        speed_side: 0.15,
        speed_hover_ascend: 0.30,
        speed_hover_descend: 0.25,
        speed_hover_slow: 0.07,
        sprint_speed: 1.3,
        sprint_speed_vert: 1.15,
        sprint_fuel: 2.7,
    },
    Tier {
        id: "ironjetpacks:steel",
        creative: false,
        capacity: 12_000_000,
        usage: 350,
        speed_vert: 0.67,
        accel_vert: 0.135,
        speed_side: 0.155,
        speed_hover_ascend: 0.35,
        speed_hover_descend: 0.25,
        speed_hover_slow: 0.025,
        sprint_speed: 1.5,
        sprint_speed_vert: 1.25,
        sprint_fuel: 3.2,
    },
    Tier {
        id: "ironjetpacks:electrum",
        creative: false,
        capacity: 10_000_000,
        usage: 310,
        speed_vert: 0.79,
        accel_vert: 0.14,
        speed_side: 0.17,
        speed_hover_ascend: 0.37,
        speed_hover_descend: 0.25,
        speed_hover_slow: 0.03,
        sprint_speed: 1.6,
        sprint_speed_vert: 1.3,
        sprint_fuel: 3.5,
    },
    Tier {
        id: "ironjetpacks:invar",
        creative: false,
        capacity: 12_000_000,
        usage: 350,
        speed_vert: 0.61,
        accel_vert: 0.13,
        speed_side: 0.15,
        speed_hover_ascend: 0.34,
        speed_hover_descend: 0.25,
        speed_hover_slow: 0.03,
        sprint_speed: 1.5,
        sprint_speed_vert: 1.25,
        sprint_fuel: 3.2,
    },
    Tier {
        id: "ironjetpacks:platinum",
        creative: false,
        capacity: 36_000_000,
        usage: 720,
        speed_vert: 0.92,
        accel_vert: 0.155,
        speed_side: 0.193,
        speed_hover_ascend: 0.42,
        speed_hover_descend: 0.25,
        speed_hover_slow: 0.005,
        sprint_speed: 1.8,
        sprint_speed_vert: 1.4,
        sprint_fuel: 3.8,
    },
];

/// The tier whose component id is `id` (the full namespaced value the
/// `ironjetpacks:jetpack_id` component carries), or `None` for an
/// unknown id. Upstream resolves the same way:
/// `JetpackRegistry.getJetpackById` (`JetpackRegistry.java:81-83`)
/// falls back to the zero-stat UNDEFINED tier, which the glue refuses.
#[must_use]
pub fn tier_by_id(id: &str) -> Option<Tier> {
    TIERS.iter().copied().find(|tier| tier.id == id)
}

/// The tier a worn stack flies as, from its `jetpack_id` component
/// value. Absent means [`IRON`]: stacks made before the component
/// existed (0.2.3 and earlier) are iron by construction, so their
/// behaviour is unchanged (the recorded narrowing of upstream's
/// absent→UNDEFINED, `JetpackUtils.java:126-134`). An explicit value
/// that names no tier is refused (`None`).
#[must_use]
pub fn resolve_tier(component: Option<&str>) -> Option<Tier> {
    match component {
        None => Some(IRON),
        Some(id) => tier_by_id(id),
    }
}

/// A fuel amount clamped to one tier's tank.
#[must_use]
pub fn clamp_fuel(amount: u32, tier: &Tier) -> u32 {
    amount.min(tier.capacity)
}

/// The numeric tier of a craftable tier id, from the recipe generation
/// table (`tools/gen_recipes.py` TIERS, upstream `ModJetpacks.java:10-24`
/// numeric `tier` field): wood 0; stone/copper 1; iron/bronze/silver 2;
/// gold/steel/electrum/invar 3; diamond/platinum 4; emerald 5. The
/// creative tier is declared upstream but unnumbered there (its crafting
/// material is null, so it has no recipes), and unknown ids have none.
const NUMERIC_TIERS: [(&str, u32); 13] = [
    ("ironjetpacks:wood", 0),
    ("ironjetpacks:stone", 1),
    ("ironjetpacks:copper", 1),
    ("ironjetpacks:iron", 2),
    ("ironjetpacks:bronze", 2),
    ("ironjetpacks:silver", 2),
    ("ironjetpacks:gold", 3),
    ("ironjetpacks:steel", 3),
    ("ironjetpacks:electrum", 3),
    ("ironjetpacks:invar", 3),
    ("ironjetpacks:diamond", 4),
    ("ironjetpacks:platinum", 4),
    ("ironjetpacks:emerald", 5),
];

#[must_use]
pub fn numeric_tier(id: &str) -> Option<u32> {
    NUMERIC_TIERS
        .iter()
        .find(|(tier_id, _)| *tier_id == id)
        .map(|(_, numeric)| *numeric)
}

/// The target tier of an upgrade craft, when `recipe` is one of the twelve
/// `<tier>_jetpack` upgrade recipes and the centre jetpack (its tier
/// component value) is a predecessor: upstream's centre ingredient tests
/// `jetpack.tier == this.tier` for numeric tier − 1
/// (`JetpackTierIngredient`), and its assemble copies the input jetpack's
/// components onto the result before overriding `jetpack_id`
/// (`JetpackUpgradeRecipe.java:56-66`) — the carry-over the glue lands
/// through `item_crafted`. A legacy centre with no component resolves to
/// iron by [`resolve_tier`], as everywhere else in the port.
#[must_use]
pub fn upgrade_target(recipe: &str, centre_component: Option<&str>) -> Option<Tier> {
    let name = recipe
        .strip_prefix("ironjetpacks:")?
        .strip_suffix("_jetpack")?;
    let target = tier_by_id(&format!("ironjetpacks:{name}"))?;
    let centre = resolve_tier(centre_component)?;
    let target_num = numeric_tier(target.id)?;
    let centre_num = numeric_tier(centre.id)?;
    (target_num > 0 && centre_num + 1 == target_num).then_some(target)
}

/// What the player's input and body say this tick.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Input {
    /// `InputHandler.isHoldingUp`: the jump/ascend key is held.
    pub up: bool,
    /// `InputHandler.isHoldingDown`: the descend key (sneak) is held.
    pub down: bool,
    /// `InputHandler.isHoldingSprint` or `Player.isSprinting`.
    pub sprint: bool,
    /// `InputHandler.isHoldingForwards`: forward held.
    pub forward: bool,
    /// `InputHandler.isHoldingBackwards`: back held.
    pub back: bool,
    /// `InputHandler.isHoldingLeft`: left held.
    pub left: bool,
    /// `InputHandler.isHoldingRight`: right held.
    pub right: bool,
    /// `Player.isCrouching`: halves the sideways speed
    /// (`PlayerTickHandler.java:69`).
    pub crouching: bool,
    /// `Player.isFallFlying`: no sideways move while gliding (`:72`).
    pub fall_flying: bool,
    /// `Entity.getYRot` in degrees: the facing the push follows.
    pub yaw_deg: f64,
    pub on_ground: bool,
    pub in_water: bool,
}

/// The jetpack's per-item state for one tick.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct State {
    /// The engine component; upstream defaults it off, the slice keeps it on.
    pub engine_on: bool,
    /// The hover component (`ironjetpacks:hover`), toggled by key or command.
    pub hover: bool,
    /// A creative player spends no fuel and flies with an empty tank.
    pub creative: bool,
    /// `JetpackUtils.getThrottle`: 0.1 to 1.0.
    pub throttle: f64,
    /// Energy left at the start of the tick.
    pub fuel: u32,
}

/// What one tick does.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Step {
    /// Energy left after this tick's extraction.
    pub fuel: u32,
    /// The energy this tick takes out of the tank (upstream's `extractEnergy`
    /// result): 0 on an idle tick, the clamped remainder on a short tank.
    pub spent: u32,
    /// The vertical velocity to set, when the jetpack thrusts this tick.
    pub velocity_y: Option<f64>,
    /// The horizontal push (`[x, z]`, blocks/tick added) when a direction
    /// is held on a thrusting tick; `None` pushes nothing.
    pub velocity_xz: Option<[f64; 2]>,
}

/// One `PlayerTickEvent.Pre` for a worn jetpack. `motion_y` is the player's
/// current vertical velocity.
pub fn step(tier: &Tier, state: State, input: Input, motion_y: f64) -> Step {
    let idle = Step {
        fuel: state.fuel,
        spent: 0,
        velocity_y: None,
        velocity_xz: None,
    };
    if !state.engine_on {
        return idle;
    }
    // `PlayerTickHandler.java:27`: the ascend key, or hover while airborne.
    if !(input.up || (state.hover && !input.on_ground)) {
        return idle;
    }
    // `PlayerTickHandler.java:35`: a sprinting player burns the multiplier.
    let usage = if input.sprint {
        (f64::from(tier.usage) * tier.sprint_fuel) as u32
    } else {
        tier.usage
    };
    // `PlayerTickHandler.java:40-45`: creative players extract nothing.
    let fuel = if state.creative {
        state.fuel
    } else {
        state.fuel.saturating_sub(usage)
    };
    let spent = state.fuel - fuel;
    // `PlayerTickHandler.java:51`: the tank is read after the extraction, so
    // the tick that empties it does not thrust.
    if fuel == 0 && !state.creative {
        return Step {
            fuel,
            spent,
            velocity_y: None,
            velocity_xz: None,
        };
    }
    // `PlayerTickHandler.java:32`: stronger acceleration from rest/falling.
    let accel = tier.accel_vert * if motion_y < 0.3 { 2.5 } else { 1.0 };
    // `PlayerTickHandler.java:53`: only a rising or level sprint gets it.
    let sprint = if motion_y >= 0.0 && input.sprint {
        tier.sprint_speed_vert
    } else {
        1.0
    };
    let velocity_y = match (input.up, state.hover) {
        (true, false) => {
            // `PlayerTickHandler.java:33`: water quarters the vertical cap.
            let cap = tier.speed_vert * if input.in_water { 0.4 } else { 1.0 };
            (motion_y + accel).min(cap) * state.throttle * sprint
        }
        (true, true) => {
            if input.down {
                // `PlayerTickHandler.java:60`.
                (motion_y + accel).min(-tier.speed_hover_slow)
            } else {
                // `PlayerTickHandler.java:62`.
                (motion_y + accel).min(tier.speed_hover_ascend) * state.throttle * sprint
            }
        }
        (false, true) => {
            // `PlayerTickHandler.java:31,66`: the slow fall, or the descend
            // speed while the descend key is held.
            let hover_speed = if input.down {
                tier.speed_hover_descend
            } else {
                tier.speed_hover_slow
            };
            (motion_y + accel).min(-hover_speed)
        }
        (false, false) => unreachable!("the trigger above returned"),
    };
    Step {
        fuel,
        spent,
        velocity_y: Some(velocity_y),
        velocity_xz: horizontal_push(tier, input, state.throttle),
    }
}

/// One tick's horizontal push, upstream `PlayerTickHandler.java:69-88`
/// inside the same gate as the vertical thrust: crouching halves
/// `speedSide`, throttle scales the sideways speed, sprinting multiplies
/// the forward speed by `sprintSpeed` (and, as upstream has it there,
/// throttle again); back travels at −0.8×. The local (forward, left)
/// vector is rotated by the facing yaw the way the pin's `moveRelative`
/// rotates it (`living_air.rs`: `x·cos − z·sin`, `z·cos + x·sin`).
/// Nothing held, or gliding, pushes nothing.
fn horizontal_push(tier: &Tier, input: Input, throttle: f64) -> Option<[f64; 2]> {
    if input.fall_flying || !(input.forward || input.back || input.left || input.right) {
        return None;
    }
    let sideways = tier.speed_side * if input.crouching { 0.5 } else { 1.0 } * throttle;
    let forward_speed = sideways * if input.sprint { tier.sprint_speed } else { 1.0 } * throttle;
    let (mut local_x, mut local_z) = (0.0, 0.0);
    if input.forward {
        local_z += forward_speed;
    }
    if input.back {
        local_z -= sideways * 0.8;
    }
    if input.left {
        local_x += sideways;
    }
    if input.right {
        local_x -= sideways;
    }
    let yaw = input.yaw_deg.to_radians();
    let (sin, cos) = yaw.sin_cos();
    Some([local_x * cos - local_z * sin, local_z * cos + local_x * sin])
}

/// Whether the engine loop should sound, upstream `JetpackUtils.isFlying`
/// (`JetpackUtils.java:23-42`): a spectator never flies; the worn stack
/// must be a jetpack with its engine on and fuel in the tank (creative
/// players and creative tiers fly empty); then hover mode triggers on
/// being airborne and plain flight on the ascend key.
pub fn engine_sound_wanted(
    spectator: bool,
    equipped: bool,
    engine_on: bool,
    fuel_ok: bool,
    hovering: bool,
    airborne: bool,
    holding_up: bool,
) -> bool {
    if spectator || !equipped || !engine_on || !fuel_ok {
        return false;
    }
    if hovering { airborne } else { holding_up }
}

/// Exhaust nozzle offsets from the player origin, upstream
/// `JetpackClientHandler.java:32-35`: (±0.18, −0.90, −0.30) rotated by
/// body yaw the way the pin's `moveRelative` rotates (see
/// [`horizontal_push`]); crouching drops the nozzles a further 0.10 and
/// back 0.30. The caller adds the player's position plus (0, 1.5, 0).
pub fn nozzle_offsets(yaw_deg: f64, crouching: bool) -> [[f64; 3]; 2] {
    let (drop_y, back_z) = if crouching {
        (1.00, 0.60)
    } else {
        (0.90, 0.30)
    };
    let yaw = yaw_deg.to_radians();
    let (sin, cos) = yaw.sin_cos();
    [-0.18, 0.18].map(|x| {
        let z = -back_z;
        [x * cos - z * sin, -drop_y, z * cos + x * sin]
    })
}

/// Particles sent per nozzle per type on one tick: upstream spawns one
/// flame and one smoke at each nozzle per client tick while flying
/// (`JetpackClientHandler.java:39-44`); idle sends nothing.
pub fn exhaust_count(thrusting: bool) -> i32 {
    if thrusting { 1 } else { 0 }
}

/// `PlayerInput`'s flag bits (`horizon-protocol/src/packets/play.rs`), as
/// `native_player_input` hands them to the server for a guest.
pub const FLAG_FORWARD: i32 = 1;
pub const FLAG_BACK: i32 = 2;
pub const FLAG_LEFT: i32 = 4;
pub const FLAG_RIGHT: i32 = 8;
pub const FLAG_JUMP: i32 = 16;
pub const FLAG_SHIFT: i32 = 32;
pub const FLAG_SPRINT: i32 = 64;

/// The input a guest's flags carry (`PlayerTickHandler`'s seven booleans,
/// `InputHandler.java:52-60`).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Flags {
    /// Jump: upstream's ascend key.
    pub up: bool,
    /// Shift: upstream's descend key (used by the hover rules).
    pub down: bool,
    /// Sprint: the vertical and fuel multiplier.
    pub sprint: bool,
    /// Forward held: the `speedForward` push.
    pub forward: bool,
    /// Back held: the −0.8× push.
    pub back: bool,
    /// Left held: the sideways push.
    pub left: bool,
    /// Right held: the sideways push.
    pub right: bool,
}

/// Decode a guest's `PlayerInput` flags.
pub fn input_from_flags(flags: i32) -> Flags {
    Flags {
        up: flags & FLAG_JUMP != 0,
        down: flags & FLAG_SHIFT != 0,
        sprint: flags & FLAG_SPRINT != 0,
        forward: flags & FLAG_FORWARD != 0,
        back: flags & FLAG_BACK != 0,
        left: flags & FLAG_LEFT != 0,
        right: flags & FLAG_RIGHT != 0,
    }
}

/// The bar `JetpackItem` (26.1) shows under a worn or held jetpack:
/// `getBarWidth` is `round(13 - (capacity - stored) * 13 / capacity)`,
/// `getBarColor` is `hsvToRgb(stored / capacity / 3, 1, 1)`, and
/// `isBarVisible` holds for every non-creative tier (the iron tier here).
/// Returns `(width 0..=13, rgb)`, or `None` when there is no tank to show:
/// an unknown stack (no fuel reading) or a tier with no capacity.
/// Charge above capacity clamps to a full bar.
pub fn item_bar(fuel: Option<u32>, capacity: u32) -> Option<(i32, u32)> {
    let fuel = fuel?.min(capacity);
    if capacity == 0 {
        return None;
    }
    let missing = capacity - fuel;
    let width = (13.0f32 - missing as f32 * 13.0 / capacity as f32).round() as i32;
    let fraction = fuel as f32 / capacity as f32;
    Some((width.clamp(0, 13), hsv_rgb(fraction / 3.0)))
}

/// `Mth.hsvToRgb(hue, 1, 1)` packed as RGB, with Java's float arithmetic
/// and truncation (the same calculation as the pin's damage bar).
fn hsv_rgb(hue: f32) -> u32 {
    let h = (hue * 6.0) as i32 % 6;
    let f = hue * 6.0 - h as f32;
    let (r, g, b) = match h {
        0 => (1.0, f, 0.0),
        1 => (1.0 - f, 1.0, 0.0),
        2 => (0.0, 1.0, f),
        3 => (0.0, 1.0 - f, 1.0),
        4 => (f, 0.0, 1.0),
        _ => (1.0, 0.0, 1.0 - f),
    };
    let channel = |v: f32| (v * 255.0) as i32;
    (channel(r) as u32) << 16 | (channel(g) as u32) << 8 | channel(b) as u32
}

/// The hover switch after a toggle request. Turning hover on needs the
/// engine on and fuel in the tank (a creative player flies empty, as in
/// [`step`]); turning it off always works. Upstream's `toggleHover` flips
/// its `JETPACK_HOVER` component (default off) unconditionally; the engine
/// and fuel gates here are this slice's stated rule, applied on top.
pub fn toggle_hover(hover: bool, engine_on: bool, fuel: u32, creative: bool) -> bool {
    if hover {
        return false;
    }
    engine_on && (creative || fuel > 0)
}

/// The hover switch after an explicit on/off request: setting the current
/// state changes nothing, switching off always works, and switching on
/// needs the engine on with fuel (or a creative player).
pub fn set_hover(hover: bool, target: bool, engine_on: bool, fuel: u32, creative: bool) -> bool {
    if target == hover {
        return hover;
    }
    if !target {
        return false;
    }
    engine_on && (creative || fuel > 0)
}

/// Upstream's throttle bounds (`JetpackUtils.getThrottle` defaults to 1.0;
/// increment/decrement move by 0.2 inside [0.2, 1.0]).
pub const THROTTLE_MIN: f64 = 0.2;
/// See [`THROTTLE_MIN`].
pub const THROTTLE_MAX: f64 = 1.0;
/// See [`THROTTLE_MIN`].
pub const THROTTLE_STEP: f64 = 0.2;

/// One increment-throttle press: `min(throttle + 0.2, 1.0)` below the cap,
/// unchanged at or above it (upstream `incrementThrottle`).
pub fn throttle_up(throttle: f64) -> f64 {
    if throttle >= THROTTLE_MAX {
        throttle
    } else {
        (throttle + THROTTLE_STEP).min(THROTTLE_MAX)
    }
}

/// One decrement-throttle press: `max(throttle - 0.2, 0.2)` above the
/// floor, unchanged at or below it (upstream `decrementThrottle`).
pub fn throttle_down(throttle: f64) -> f64 {
    if throttle <= THROTTLE_MIN {
        throttle
    } else {
        (throttle - THROTTLE_STEP).max(THROTTLE_MIN)
    }
}

/// Whether an `input_key` event is a fresh press of the key a mod binding
/// is bound to, by its physical name (`key.keyboard.h`) or the layout name
/// the event carries. A release, a repeat, an unbound mapping or another
/// key never counts (upstream `KeyMapping.consumeClick` on a press).
pub fn key_presses(bound: Option<&str>, key: &str, layout_key: Option<&str>, press: bool) -> bool {
    press
        && bound
            .is_some_and(|bound| bound == key || layout_key.is_some_and(|layout| bound == layout))
}

// ---- the jetpack HUD (upstream `client/handler/HudHandler.java`) ----

/// Which side of the HUD the text sits on (`HudHandler.getHudPos`'s
/// `side`: 0 = bar on the left with the text to its right, 1 = mirrored).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum HudSide {
    /// Bar on the left, text to its right.
    Left,
    /// Bar on the right, text to its left.
    Right,
}

/// One frame's GUI-space placement of the jetpack HUD
/// (`HudHandler.getHudPos` plus the blit offsets, in GUI pixels).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct HudPlacement {
    /// The energy bar's rectangle: x, y, width, height in GUI pixels.
    pub bar: [f32; 4],
    /// The text column: its left edge on [`HudSide::Left`], its right edge
    /// on [`HudSide::Right`] (each line is measured and subtracted).
    pub text_x: f32,
    /// The top of the fuel line; throttle, engine and hover follow at
    /// [`HUD_TEXT_LINE_STEPS`].
    pub text_y: f32,
    /// Which side the text is on.
    pub side: HudSide,
}

/// The vertical gaps from the fuel line to the throttle, engine and hover
/// lines (`HudHandler.java`: the anchor's -21, -6, +4 and +14).
pub const HUD_TEXT_LINE_STEPS: [f32; 3] = [15.0, 10.0, 10.0];

/// The upstream HUD's pose scale (`matrix.scale(0.33F, 0.33F)`).
pub const HUD_SCALE: f32 = 0.33;

/// The energy bar's drawn height: 156 texels at [`HUD_SCALE`].
pub const HUD_BAR_HEIGHT: f32 = 156.0 * HUD_SCALE;

/// The slide distance in GUI pixels: upstream's `getOffset` slides 70 units
/// before the 0.33 pose and the pose scales them back, so the bar moves
/// exactly 70 screen pixels.
pub const HUD_SLIDE: f32 = 70.0;

/// Where the HUD draws for one frame: upstream's six position presets,
/// the offsets and the slide progress. `gui_w`/`gui_h` are the GUI-scaled
/// window size (`DrawContext::size`), `progress` is the slide animation
/// (0 shown, 1 hidden; `HudHandler.java:92-113`). None for an unknown
/// preset, and the caller draws nothing once progress reaches 1.
#[must_use]
pub fn hud_layout(
    gui_w: i32,
    gui_h: i32,
    position: i32,
    offset_x: i32,
    offset_y: i32,
    progress: f64,
) -> Option<HudPlacement> {
    let (x, y, side) = match position {
        0 => (10 + offset_x, 30 + offset_y, HudSide::Left),
        1 => (10 + offset_x, gui_h / 2 + offset_y, HudSide::Left),
        2 => (10 + offset_x, gui_h - 30 + offset_y, HudSide::Left),
        3 => (gui_w - 8 - offset_x, 30 + offset_y, HudSide::Right),
        4 => (gui_w - 8 - offset_x, gui_h / 2 + offset_y, HudSide::Right),
        5 => (gui_w - 8 - offset_x, gui_h - 30 + offset_y, HudSide::Right),
        _ => return None,
    };
    let slide = (f64::from(HUD_SLIDE) * progress) as f32;
    let x = x as f32 + if side == HudSide::Left { -slide } else { slide };
    let y = y as f32;
    Some(HudPlacement {
        // The blit's 28x156 at the 0.33 pose, offset -18/-78 in texture
        // space (`HudHandler.java:57-63`).
        bar: [
            x - 18.0 * HUD_SCALE,
            y - 78.0 * HUD_SCALE,
            28.0 * HUD_SCALE,
            HUD_BAR_HEIGHT,
        ],
        text_x: if side == HudSide::Left {
            x + 6.0
        } else {
            x - 8.0
        },
        text_y: y - 21.0,
        side,
    })
}

/// The drawn height of the HUD's energy fill in GUI pixels: upstream
/// `getEnergyBarScaled` is `(int)(energy * 156 / capacity)` in texture
/// space (0 when either is 0), then the pose scale applies. Charge above
/// capacity clamps to the full bar.
#[must_use]
pub fn hud_bar_height(energy: u32, capacity: u32) -> f32 {
    if capacity == 0 || energy == 0 {
        return 0.0;
    }
    let texels = u64::from(energy.min(capacity)) * 156 / u64::from(capacity);
    texels as f32 * HUD_SCALE
}

/// The HUD's compact fuel readout (`HudHandler.getFuelComponent`):
/// `N FE` below 1000, else `Nk FE`, `N.MM FE`, `N.MG FE` with integer
/// truncation of the fraction.
#[must_use]
pub fn hud_fuel_text(energy: u32) -> String {
    if energy >= 1_000_000_000 {
        let big = energy / 1_000_000_000;
        let small = (energy - big * 1_000_000_000) / 100_000_000;
        if small == 0 {
            format!("{big}G FE")
        } else {
            format!("{big}.{small}G FE")
        }
    } else if energy >= 1_000_000 {
        let big = energy / 1_000_000;
        let small = (energy - big * 1_000_000) / 100_000;
        if small == 0 {
            format!("{big}M FE")
        } else {
            format!("{big}.{small}M FE")
        }
    } else if energy >= 1000 {
        format!("{}k FE", energy / 1000)
    } else {
        format!("{energy} FE")
    }
}

/// One frame of the HUD slide animation: the progress eases toward 1 while
/// hidden and toward 0 while shown, by `speed` a frame, clamped
/// (`HudHandler.java:47`: `Math.clamp(0, animationStep + animationProgress, 1)`).
#[must_use]
pub fn hud_animation_step(progress: f64, hidden: bool, speed: f64) -> f64 {
    let step = if hidden { speed } else { -speed };
    (step + progress).clamp(0.0, 1.0)
}

/// The HUD switch after a request: a bare `hud` toggles, `hud on|off`
/// sets (`JetpackUtils.toggleHUD` flips the stack component; the explicit
/// form is the command's own shape, as with the engine).
#[must_use]
pub fn hud_toggle(current: bool, requested: Option<bool>) -> bool {
    requested.unwrap_or(!current)
}

/// The client config file ported from upstream's CLIENT spec
/// (`ModConfigs.java:21-59`): `config/ironjetpacks-client.toml`, the
/// NeoForge `<mod id>-client.toml` spelling the pin's `Config::new`
/// also derives.
pub const CONFIG_FILE: &str = "ironjetpacks-client.toml";

/// Upstream's client settings (`ModConfigs.java:21-59`): the `[General]`
/// sound/particle toggles and the `[HUD]` block (enable, position, offsets,
/// animation speed, show-over-chat), all defaulted as upstream.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct ClientConfig {
    /// `jetpackSounds` (`ENABLE_JETPACK_SOUNDS`, default true).
    pub jetpack_sounds: bool,
    /// `jetpackParticles` (`ENABLE_JETPACK_PARTICLES`, default true).
    pub jetpack_particles: bool,
    /// `[HUD] enable` (`ENABLE_HUD`, default true).
    pub hud_enabled: bool,
    /// `[HUD] position`, 0..=5 (`HUD_POSITION`, default 1: middle left).
    pub hud_position: i32,
    /// `[HUD] offsetX` (`HUD_OFFSET_X`, default 0).
    pub hud_offset_x: i32,
    /// `[HUD] offsetY` (`HUD_OFFSET_Y`, default 0).
    pub hud_offset_y: i32,
    /// `[HUD] animationSpeed`, 0..=1 (`HUD_ANIMATION_SPEED`, default 0.1).
    pub hud_animation_speed: f64,
    /// `[HUD] showOverChat` (`SHOW_HUD_OVER_CHAT`, default false). Parsed
    /// and reported, but the pin exposes no open-screen read, so the chat
    /// screen cannot be detected (recorded gap).
    pub hud_show_over_chat: bool,
}

impl Default for ClientConfig {
    fn default() -> Self {
        Self {
            jetpack_sounds: true,
            jetpack_particles: true,
            hud_enabled: true,
            hud_position: 1,
            hud_offset_x: 0,
            hud_offset_y: 0,
            hud_animation_speed: 0.1,
            hud_show_over_chat: false,
        }
    }
}

/// Parse the client config text the game hands back at
/// `config_loading` (TOML by convention, parsed here): the `[General]`
/// booleans `jetpackSounds`/`jetpackParticles` and the `[HUD]` keys
/// `enable`/`position`/`offsetX`/`offsetY`/`animationSpeed`/`showOverChat`,
/// `#` comments tolerated. A missing or malformed value keeps upstream's
/// default (or the earlier line's value); position clamps to 0..=5 and
/// animation speed to 0..=1, as upstream's `defineInRange`.
#[must_use]
pub fn parse_client_config(text: &str) -> ClientConfig {
    let mut config = ClientConfig::default();
    for raw in text.lines() {
        let line = raw.trim();
        if line.is_empty() || line.starts_with('#') || line.starts_with('[') {
            continue;
        }
        let Some((key, value)) = line.split_once('=') else {
            continue;
        };
        let value = value.split('#').next().unwrap_or("").trim();
        match key.trim() {
            "jetpackSounds" => {
                if let Ok(value) = value.parse::<bool>() {
                    config.jetpack_sounds = value;
                }
            }
            "jetpackParticles" => {
                if let Ok(value) = value.parse::<bool>() {
                    config.jetpack_particles = value;
                }
            }
            "enable" => {
                if let Ok(value) = value.parse::<bool>() {
                    config.hud_enabled = value;
                }
            }
            "position" => {
                if let Ok(value) = value.parse::<i32>() {
                    config.hud_position = value.clamp(0, 5);
                }
            }
            "offsetX" => {
                if let Ok(value) = value.parse::<i32>() {
                    config.hud_offset_x = value;
                }
            }
            "offsetY" => {
                if let Ok(value) = value.parse::<i32>() {
                    config.hud_offset_y = value;
                }
            }
            "animationSpeed" => {
                if let Ok(value) = value.parse::<f64>() {
                    config.hud_animation_speed = value.clamp(0.0, 1.0);
                }
            }
            "showOverChat" => {
                if let Ok(value) = value.parse::<bool>() {
                    config.hud_show_over_chat = value;
                }
            }
            _ => {}
        }
    }
    config
}

/// The default `ironjetpacks-client.toml` text `register_configs`
/// writes when the file is missing: upstream's `[General]` and `[HUD]`
/// keys at their defaults (`ModConfigs.java:25-56`).
#[must_use]
pub fn format_client_config(config: &ClientConfig) -> String {
    format!(
        "# Iron Jetpacks (Horizon) — client settings.\n\
         [General]\n\
         # Enable jetpack sounds?\n\
         jetpackSounds = {}\n\
         # Enable jetpack particles?\n\
         jetpackParticles = {}\n\
         [HUD]\n\
         # Enable the HUD?\n\
         enable = {}\n\
         # The position preset for the HUD.\n\
         # 0=Top Left, 1=Middle Left, 2=Bottom Left, 3=Top Right, 4=Middle Right, 5=Bottom Right\n\
         position = {}\n\
         # The X offset for the HUD.\n\
         offsetX = {}\n\
         # The Y offset for the HUD.\n\
         offsetY = {}\n\
         # The animation speed for the HUD. lower = slower, higher = faster. 1 is instant.\n\
         animationSpeed = {}\n\
         # Show HUD over the chat?\n\
         showOverChat = {}\n",
        config.jetpack_sounds,
        config.jetpack_particles,
        config.hud_enabled,
        config.hud_position,
        config.hud_offset_x,
        config.hud_offset_y,
        config.hud_animation_speed,
        config.hud_show_over_chat
    )
}

/// A command the mod owns.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Action {
    /// Not an `ironjetpacks` command.
    Unknown,
    /// `ironjetpacks fuel`: report the worn jetpack's tank.
    Query,
    /// `ironjetpacks fuel <amount>`: fill or drain the worn jetpack's tank.
    Set(u32),
    /// `ironjetpacks engine`: flip the engine.
    ToggleEngine,
    /// `ironjetpacks engine on|off`: set the engine.
    SetEngine(bool),
    /// `ironjetpacks hover`: flip hover mode.
    ToggleHover,
    /// `ironjetpacks hover on|off`: set hover mode.
    SetHover(bool),
    /// `ironjetpacks throttle`: report the throttle.
    QueryThrottle,
    /// `ironjetpacks throttle up`: one increment-throttle step.
    ThrottleUp,
    /// `ironjetpacks throttle down`: one decrement-throttle step.
    ThrottleDown,
    /// `ironjetpacks tier`: report the worn jetpack's tier.
    QueryTier,
    /// `ironjetpacks tier <name>`: stamp that tier's id on the worn stack.
    SetTier(&'static str),
    /// `ironjetpacks hud`: flip the HUD switch.
    ToggleHud,
    /// `ironjetpacks hud on|off`: set the HUD switch.
    SetHud(bool),
    /// `ironjetpacks config`: report the loaded client toggles.
    ConfigQuery,
    /// An `ironjetpacks` command with a bad argument.
    Bad,
}

/// Parse `/ironjetpacks fuel [amount]` or `/ironjetpacks engine [on|off]`
/// (without the leading slash).
pub fn parse(command: &str) -> Action {
    let mut words = command.split_whitespace();
    match (words.next(), words.next(), words.next()) {
        (Some("ironjetpacks"), Some("fuel"), None) => Action::Query,
        (Some("ironjetpacks"), Some("fuel"), Some(amount)) if words.next().is_none() => {
            // The amount is returned raw; the glue clamps it to the worn
            // stack's tier (`clamp_fuel`), so a diamond tank can be filled
            // past the iron capacity.
            match amount.parse::<u32>() {
                Ok(amount) => Action::Set(amount),
                Err(_) => Action::Bad,
            }
        }
        (Some("ironjetpacks"), Some("engine"), None) => Action::ToggleEngine,
        (Some("ironjetpacks"), Some("engine"), Some(on)) if words.next().is_none() => match on {
            "on" => Action::SetEngine(true),
            "off" => Action::SetEngine(false),
            _ => Action::Bad,
        },
        (Some("ironjetpacks"), Some("hover"), None) => Action::ToggleHover,
        (Some("ironjetpacks"), Some("hover"), Some(on)) if words.next().is_none() => match on {
            "on" => Action::SetHover(true),
            "off" => Action::SetHover(false),
            _ => Action::Bad,
        },
        (Some("ironjetpacks"), Some("throttle"), None) => Action::QueryThrottle,
        (Some("ironjetpacks"), Some("throttle"), Some(step)) if words.next().is_none() => {
            match step {
                "up" => Action::ThrottleUp,
                "down" => Action::ThrottleDown,
                _ => Action::Bad,
            }
        }
        (Some("ironjetpacks"), Some("tier"), None) => Action::QueryTier,
        (Some("ironjetpacks"), Some("tier"), Some(name)) if words.next().is_none() => {
            // The player names a tier by its bare name (`diamond`); the
            // component stores the full id. An unknown name is refused.
            let id = format!("ironjetpacks:{name}");
            match tier_by_id(&id) {
                Some(tier) => Action::SetTier(tier.id),
                None => Action::Bad,
            }
        }
        (Some("ironjetpacks"), Some("hud"), None) => Action::ToggleHud,
        (Some("ironjetpacks"), Some("hud"), Some(on)) if words.next().is_none() => match on {
            "on" => Action::SetHud(true),
            "off" => Action::SetHud(false),
            _ => Action::Bad,
        },
        (Some("ironjetpacks"), Some("config"), None) => Action::ConfigQuery,
        (Some("ironjetpacks"), _, _) => Action::Bad,
        _ => Action::Unknown,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn input(up: bool) -> Input {
        Input {
            up,
            down: false,
            sprint: false,
            forward: false,
            back: false,
            left: false,
            right: false,
            crouching: false,
            fall_flying: false,
            yaw_deg: 0.0,
            on_ground: true,
            in_water: false,
        }
    }

    fn state(fuel: u32) -> State {
        State {
            engine_on: true,
            hover: false,
            creative: false,
            throttle: 1.0,
            fuel,
        }
    }

    fn velocity(step: Step) -> f64 {
        step.velocity_y.expect("the jetpack thrusts")
    }

    #[test]
    fn engine_off_does_nothing() {
        let mut state = state(1_000);
        state.engine_on = false;
        let step = step(&IRON, state, input(true), 0.0);
        assert_eq!(step.fuel, 1_000);
        assert_eq!(step.velocity_y, None);
    }

    #[test]
    fn no_up_input_without_hover_does_nothing() {
        let step = step(&IRON, state(1_000), input(false), 0.0);
        assert_eq!(step.fuel, 1_000);
        assert_eq!(step.velocity_y, None);
    }

    #[test]
    fn ascent_accelerates_below_the_point_three_threshold() {
        // accelVert 0.12 x 2.5 while the player is slower than 0.3/tick.
        let step = step(&IRON, state(1_000), input(true), 0.0);
        assert_eq!(velocity(step), 0.3);
        assert_eq!(step.fuel, 880);
    }

    #[test]
    fn ascent_uses_the_plain_acceleration_at_or_above_point_three() {
        let step = step(&IRON, state(1_000), input(true), 0.35);
        assert_eq!(velocity(step), 0.41);
    }

    #[test]
    fn ascent_caps_at_the_vertical_speed() {
        let step = step(&IRON, state(1_000), input(true), 0.41);
        assert_eq!(velocity(step), 0.41);
    }

    #[test]
    fn water_quarters_the_vertical_cap() {
        let mut input = input(true);
        input.in_water = true;
        let step = step(&IRON, state(1_000), input, 0.0);
        assert_eq!(velocity(step), 0.164);
    }

    #[test]
    fn sprint_multiplies_the_ascent() {
        let mut input = input(true);
        input.sprint = true;
        let step = step(&IRON, state(1_000), input, 0.0);
        // min(0.3, 0.41) x 1.05.
        assert_eq!(velocity(step), 0.315);
        // 120 x 2.1, truncated as upstream's (int) cast.
        assert_eq!(step.fuel, 748);
    }

    #[test]
    fn sprint_does_not_multiply_a_fall() {
        let mut input = input(true);
        input.sprint = true;
        let step = step(&IRON, state(1_000), input, -0.2);
        // min(-0.2 + 0.3, 0.41) x 1.0: the multiplier needs motionY >= 0.
        assert!((velocity(step) - 0.1).abs() < 1e-9);
    }

    #[test]
    fn throttle_scales_the_ascent() {
        let mut state = state(1_000);
        state.throttle = 0.5;
        let step = step(&IRON, state, input(true), 0.0);
        assert_eq!(velocity(step), 0.15);
    }

    #[test]
    fn the_last_fuel_tick_still_thrusts() {
        let step = step(&IRON, state(200), input(true), 0.0);
        assert_eq!(step.fuel, 80);
        assert_eq!(velocity(step), 0.3);
    }

    #[test]
    fn the_tick_that_empties_the_tank_does_not_thrust() {
        // Upstream extracts first, then asks whether any energy is left.
        let step = step(&IRON, state(100), input(true), 0.0);
        assert_eq!(step.fuel, 0);
        assert_eq!(step.velocity_y, None);
    }

    #[test]
    fn an_empty_tank_does_not_thrust() {
        let step = step(&IRON, state(0), input(true), 0.0);
        assert_eq!(step.fuel, 0);
        assert_eq!(step.velocity_y, None);
    }

    #[test]
    fn creative_does_not_drain_and_flies_empty() {
        let mut state = state(0);
        state.creative = true;
        let step = step(&IRON, state, input(true), 0.0);
        assert_eq!(step.fuel, 0);
        assert_eq!(velocity(step), 0.3);
    }

    #[test]
    fn hover_without_up_descends_at_the_slow_speed() {
        let mut state = state(1_000);
        state.hover = true;
        let mut input = input(false);
        input.on_ground = false;
        let step = step(&IRON, state, input, 0.0);
        // min(0 + 0.3, -0.075).
        assert_eq!(velocity(step), -0.075);
    }

    #[test]
    fn hover_with_down_descends_at_the_descend_speed() {
        let mut state = state(1_000);
        state.hover = true;
        let mut input = input(false);
        input.on_ground = false;
        input.down = true;
        let step = step(&IRON, state, input, 0.0);
        assert_eq!(velocity(step), -0.25);
    }

    #[test]
    fn hover_on_the_ground_without_up_does_nothing() {
        let mut state = state(1_000);
        state.hover = true;
        let step = step(&IRON, state, input(false), 0.0);
        assert_eq!(step.velocity_y, None);
        assert_eq!(step.fuel, 1_000);
    }

    #[test]
    fn hover_ascends_at_the_hover_cap() {
        let mut state = state(1_000);
        state.hover = true;
        let mut input = input(true);
        input.on_ground = false;
        let step = step(&IRON, state, input, 0.0);
        assert_eq!(velocity(step), 0.27);
    }

    #[test]
    fn hover_down_while_ascending_uses_the_slow_fall_speed() {
        // Upstream's `-jetpack.speedHoverSlow` in the hover + up + down branch.
        let mut state = state(1_000);
        state.hover = true;
        let mut input = input(true);
        input.on_ground = false;
        input.down = true;
        let step = step(&IRON, state, input, 0.0);
        assert_eq!(velocity(step), -0.075);
    }

    #[test]
    fn parses_the_fuel_query() {
        assert_eq!(parse("ironjetpacks fuel"), Action::Query);
    }

    #[test]
    fn parses_a_fuel_amount() {
        assert_eq!(parse("ironjetpacks fuel 0"), Action::Set(0));
        assert_eq!(parse("ironjetpacks fuel 1234"), Action::Set(1234));
    }

    #[test]
    fn a_fuel_amount_is_returned_raw_and_clamped_by_the_worn_tier() {
        // The parser no longer clamps to the iron tier: the worn stack's
        // tier decides, through `clamp_fuel` in the glue.
        assert_eq!(parse("ironjetpacks fuel 9999999"), Action::Set(9_999_999));
        let diamond = tier_by_id("ironjetpacks:diamond").expect("diamond tier");
        assert_eq!(clamp_fuel(30_000_000, &diamond), 30_000_000);
        assert_eq!(clamp_fuel(99_999_999, &diamond), 30_000_000);
        assert_eq!(clamp_fuel(99_999_999, &IRON), 800_000);
    }

    /// The engine subcommand's whole grammar: the bare toggle, the literal
    /// on/off forms the command tree registers, and the raw boolean words the
    /// kept `<value:boolean>` argument never forwards (the glue rebuilds a
    /// resolved boolean as on/off before the parser sees it).
    #[test]
    fn parses_the_engine_literal_forms() {
        assert_eq!(parse("ironjetpacks engine"), Action::ToggleEngine);
        assert_eq!(parse("ironjetpacks engine on"), Action::SetEngine(true));
        assert_eq!(parse("ironjetpacks engine off"), Action::SetEngine(false));
        assert_eq!(parse("ironjetpacks engine true"), Action::Bad);
        assert_eq!(parse("ironjetpacks engine false"), Action::Bad);
        assert_eq!(parse("ironjetpacks engine on off"), Action::Bad);
    }

    #[test]
    fn rejects_other_and_bad_commands() {
        assert_eq!(parse("time set day"), Action::Unknown);
        assert_eq!(parse("ironjetpacks"), Action::Bad);
        assert_eq!(parse("ironjetpacks fuel -1"), Action::Bad);
        assert_eq!(parse("ironjetpacks fuel lots"), Action::Bad);
        assert_eq!(parse("ironjetpacks fuel 1 2"), Action::Bad);
    }

    #[test]
    fn the_spent_energy_is_the_usage_of_a_thrusting_tick() {
        let step = step(&IRON, state(1_000), input(true), 0.0);
        assert_eq!(step.spent, 120);
        assert_eq!(step.fuel, 880);
    }

    #[test]
    fn the_spent_energy_is_the_sprint_usage_when_sprinting() {
        let mut input = input(true);
        input.sprint = true;
        let step = step(&IRON, state(1_000), input, 0.0);
        assert_eq!(step.spent, 252);
        assert_eq!(step.fuel, 748);
    }

    #[test]
    fn an_idle_tick_spends_nothing() {
        assert_eq!(step(&IRON, state(1_000), input(false), 0.0).spent, 0);
        let mut engine_off = state(1_000);
        engine_off.engine_on = false;
        assert_eq!(step(&IRON, engine_off, input(true), 0.0).spent, 0);
    }

    #[test]
    fn the_tick_that_empties_the_tank_spends_what_is_left() {
        // Upstream's extract is clamped by the tank, so a short tank spends
        // its remaining energy and still does not thrust.
        let step = step(&IRON, state(100), input(true), 0.0);
        assert_eq!(step.spent, 100);
        assert_eq!(step.fuel, 0);
        assert_eq!(step.velocity_y, None);
    }

    #[test]
    fn a_creative_tick_spends_nothing() {
        let mut creative = state(0);
        creative.creative = true;
        let step = step(&IRON, creative, input(true), 0.0);
        assert_eq!(step.spent, 0);
        assert_eq!(step.velocity_y, Some(0.3));
    }

    #[test]
    fn the_guest_input_flags_carry_jump_shift_and_sprint() {
        assert_eq!(input_from_flags(0), Flags::default());
        assert_eq!(
            input_from_flags(FLAG_JUMP),
            Flags {
                up: true,
                ..Flags::default()
            }
        );
        assert_eq!(
            input_from_flags(FLAG_SHIFT),
            Flags {
                down: true,
                ..Flags::default()
            }
        );
        assert_eq!(
            input_from_flags(FLAG_SPRINT),
            Flags {
                sprint: true,
                ..Flags::default()
            }
        );
        // The direction bits decode too (guest horizontal flight, gap 5).
        assert_eq!(
            input_from_flags(1 | 2 | 4 | 8 | FLAG_JUMP | FLAG_SHIFT | FLAG_SPRINT),
            Flags {
                up: true,
                down: true,
                sprint: true,
                forward: true,
                back: true,
                left: true,
                right: true,
            }
        );
    }

    #[test]
    fn the_item_bar_at_half_charge_is_seven_yellow_pixels() {
        // 400000/800000: round(13 - 400000*13/800000) = round(6.5) = 7;
        // hue 0.5/3 at saturation/value 1 is yellow.
        assert_eq!(item_bar(Some(400_000), IRON.capacity), Some((7, 0xFF_FF00)));
    }

    #[test]
    fn the_item_bar_at_zero_charge_is_empty_and_red() {
        assert_eq!(item_bar(Some(0), IRON.capacity), Some((0, 0xFF_0000)));
    }

    #[test]
    fn the_item_bar_at_full_charge_is_thirteen_green_pixels() {
        assert_eq!(
            item_bar(Some(IRON.capacity), IRON.capacity),
            Some((13, 0x00_FF00))
        );
    }

    #[test]
    fn the_item_bar_at_quarter_charge_is_three_orange_pixels() {
        // round(13*0.25) = 3; hue 0.25/3 gives (255, 127, 0).
        assert_eq!(item_bar(Some(200_000), IRON.capacity), Some((3, 0xFF_7F00)));
    }

    #[test]
    fn the_item_bar_clamps_charge_above_capacity() {
        assert_eq!(
            item_bar(Some(900_000), IRON.capacity),
            Some((13, 0x00_FF00))
        );
    }

    #[test]
    fn no_tank_or_unknown_tier_shows_no_bar() {
        assert_eq!(item_bar(None, IRON.capacity), None);
        assert_eq!(item_bar(Some(400_000), 0), None);
    }

    #[test]
    fn hover_turns_on_only_with_engine_on_and_fuel() {
        // Brief rule: turning hover on needs the engine on and fuel > 0
        // (a creative player flies empty, as in `step`).
        assert!(toggle_hover(false, true, 1_000, false));
        assert!(!toggle_hover(false, false, 1_000, false));
        assert!(!toggle_hover(false, true, 0, false));
        assert!(toggle_hover(false, true, 0, true));
    }

    #[test]
    fn hover_turns_off_unconditionally() {
        assert!(!toggle_hover(true, true, 1_000, false));
        assert!(!toggle_hover(true, false, 0, false));
        assert!(set_hover(true, true, true, 1_000, false));
        assert!(!set_hover(true, false, true, 0, false));
        assert!(!set_hover(true, false, false, 0, false));
    }

    #[test]
    fn throttle_steps_by_a_fifth_and_clamps() {
        // Upstream `JetpackUtils.incrementThrottle`/`decrementThrottle`:
        // +/-0.2, clamped to [0.2, 1.0], default 1.0.
        assert_eq!(throttle_down(1.0), 0.8);
        assert_eq!(throttle_down(0.8), 0.6000000000000001);
        assert_eq!(throttle_down(0.2), 0.2);
        assert_eq!(throttle_down(0.4), 0.2);
        assert_eq!(throttle_up(0.2), 0.4);
        assert_eq!(throttle_up(0.8), 1.0);
        assert_eq!(throttle_up(1.0), 1.0);
    }

    #[test]
    fn parses_hover_and_throttle_commands() {
        assert_eq!(parse("ironjetpacks hover"), Action::ToggleHover);
        assert_eq!(parse("ironjetpacks hover on"), Action::SetHover(true));
        assert_eq!(parse("ironjetpacks hover off"), Action::SetHover(false));
        assert_eq!(parse("ironjetpacks hover maybe"), Action::Bad);
        assert_eq!(parse("ironjetpacks throttle"), Action::QueryThrottle);
        assert_eq!(parse("ironjetpacks throttle up"), Action::ThrottleUp);
        assert_eq!(parse("ironjetpacks throttle down"), Action::ThrottleDown);
        assert_eq!(parse("ironjetpacks throttle sideways"), Action::Bad);
    }

    #[test]
    fn a_bound_key_press_matches_its_physical_or_layout_name() {
        // The `input_key` route (upstream `consumeClick`): only a fresh press
        // of the bound key counts, by physical or layout name.
        assert!(key_presses(
            Some("key.keyboard.h"),
            "key.keyboard.h",
            None,
            true
        ));
        assert!(key_presses(
            Some("key.keyboard.h"),
            "key.keyboard.unknown",
            Some("key.keyboard.h"),
            true
        ));
        assert!(!key_presses(
            Some("key.keyboard.h"),
            "key.keyboard.h",
            None,
            false
        ));
        assert!(!key_presses(
            Some("key.keyboard.h"),
            "key.keyboard.g",
            None,
            true
        ));
        assert!(!key_presses(None, "key.keyboard.h", None, true));
    }

    #[test]
    fn the_tier_table_is_the_upstream_fourteen() {
        // `ModJetpacks.java:10-24,27-41` (26.1 branch): id, capacity,
        // usage, speedVert for every tier.
        let expected = [
            ("ironjetpacks:wood", 20_000, 32, 0.18),
            ("ironjetpacks:stone", 100_000, 70, 0.25),
            ("ironjetpacks:copper", 250_000, 85, 0.29),
            ("ironjetpacks:iron", 800_000, 120, 0.41),
            ("ironjetpacks:gold", 10_000_000, 300, 0.61),
            ("ironjetpacks:diamond", 30_000_000, 650, 0.90),
            ("ironjetpacks:emerald", 48_000_000, 880, 1.03),
            ("ironjetpacks:creative", 0, 0, 1.03),
            ("ironjetpacks:bronze", 800_000, 120, 0.41),
            ("ironjetpacks:silver", 1_200_000, 150, 0.48),
            ("ironjetpacks:steel", 12_000_000, 350, 0.67),
            ("ironjetpacks:electrum", 10_000_000, 310, 0.79),
            ("ironjetpacks:invar", 12_000_000, 350, 0.61),
            ("ironjetpacks:platinum", 36_000_000, 720, 0.92),
        ];
        assert_eq!(TIERS.len(), expected.len());
        for (tier, (id, capacity, usage, speed_vert)) in TIERS.iter().zip(expected) {
            assert_eq!(tier.id, id, "tier id at {id}");
            assert_eq!(tier.capacity, capacity, "capacity of {id}");
            assert_eq!(tier.usage, usage, "usage of {id}");
            assert_eq!(tier.speed_vert, speed_vert, "speedVert of {id}");
        }
        // The iron entry is the pre-tier port's IRON, field for field.
        assert_eq!(tier_by_id(IRON.id), Some(IRON));
    }

    #[test]
    fn tier_lookup_takes_the_full_component_id_and_refuses_unknown() {
        let diamond = tier_by_id("ironjetpacks:diamond").expect("diamond tier");
        assert_eq!(diamond.capacity, 30_000_000);
        assert_eq!(diamond.usage, 650);
        assert_eq!(diamond.speed_vert, 0.90);
        assert_eq!(diamond.accel_vert, 0.15);
        assert!(!diamond.creative);
        // Upstream's component value is an Identifier
        // (`ModDataComponentTypes.java:15`); a bare name is not one.
        assert_eq!(tier_by_id("diamond"), None);
        assert_eq!(tier_by_id("ironjetpacks:bogus"), None);
        assert_eq!(tier_by_id("ironjetpacks:unobtainium"), None);
        assert_eq!(tier_by_id(""), None);
    }

    #[test]
    fn an_absent_tier_component_means_iron_and_an_unknown_one_is_refused() {
        // Legacy 0.2.3 stacks carry no tier component and were iron;
        // upstream's absent→UNDEFINED is narrowed to that compat default
        // (recorded deviation), while an explicit unknown id is refused.
        assert_eq!(resolve_tier(None), Some(IRON));
        assert_eq!(resolve_tier(Some(IRON.id)), Some(IRON));
        assert_eq!(resolve_tier(Some("ironjetpacks:bogus")), None);
    }

    #[test]
    fn the_selected_tier_drives_speed_and_drain_in_the_flight_model() {
        let diamond = tier_by_id("ironjetpacks:diamond").expect("diamond tier");
        let mut state = state(1_000_000);
        state.fuel = 1_000_000;
        // accelVert 0.15 x 2.5 below 0.3; usage 650 FE/t.
        let thrust = step(&diamond, state, input(true), 0.0);
        assert_eq!(velocity(thrust), 0.375);
        assert_eq!(thrust.spent, 650);
        // The cap is diamond's own speedVert, not iron's 0.41.
        assert_eq!(velocity(step(&diamond, state, input(true), 0.9)), 0.90);
        // Iron through the same model is unchanged.
        let iron_step = step(&IRON, state, input(true), 0.9);
        assert_eq!(velocity(iron_step), 0.41);
        assert_eq!(iron_step.spent, 120);
    }

    #[test]
    fn the_creative_tier_burns_nothing_and_shows_no_bar() {
        let creative = tier_by_id("ironjetpacks:creative").expect("creative tier");
        assert!(creative.creative);
        assert_eq!(creative.capacity, 0);
        assert_eq!(creative.usage, 0);
        assert_eq!(item_bar(Some(0), creative.capacity), None);
    }

    #[test]
    fn parses_tier_commands_and_refuses_unknown_tier_names() {
        assert_eq!(parse("ironjetpacks tier"), Action::QueryTier);
        assert_eq!(
            parse("ironjetpacks tier diamond"),
            Action::SetTier("ironjetpacks:diamond")
        );
        assert_eq!(
            parse("ironjetpacks tier iron"),
            Action::SetTier("ironjetpacks:iron")
        );
        assert_eq!(parse("ironjetpacks tier bogus"), Action::Bad);
        assert_eq!(parse("ironjetpacks tier diamond extra"), Action::Bad);
    }

    #[test]
    fn parses_the_engine_toggle() {
        assert_eq!(parse("ironjetpacks engine"), Action::ToggleEngine);
        assert_eq!(parse("ironjetpacks engine on"), Action::SetEngine(true));
        assert_eq!(parse("ironjetpacks engine off"), Action::SetEngine(false));
        assert_eq!(parse("ironjetpacks engine maybe"), Action::Bad);
        assert_eq!(parse("ironjetpacks engine on now"), Action::Bad);
    }

    fn horizontal_input(yaw_deg: f64) -> Input {
        let mut input = input(true);
        input.forward = true;
        input.yaw_deg = yaw_deg;
        input
    }

    fn push_xz(step: Step) -> [f64; 2] {
        step.velocity_xz.expect("a horizontal push this tick")
    }

    #[test]
    fn the_tier_table_carries_speed_side_and_sprint_speed() {
        // `ModJetpacks.java:27-41` (26.1 branch): the 5th and 9th
        // `setStats` numbers (`Jetpack.java:76`).
        let expected = [
            ("ironjetpacks:wood", 0.06, 1.0),
            ("ironjetpacks:stone", 0.08, 1.0),
            ("ironjetpacks:copper", 0.10, 1.05),
            ("ironjetpacks:iron", 0.14, 1.1),
            ("ironjetpacks:gold", 0.15, 1.5),
            ("ironjetpacks:diamond", 0.19, 1.8),
            ("ironjetpacks:emerald", 0.21, 2.0),
            ("ironjetpacks:creative", 0.21, 2.0),
            ("ironjetpacks:bronze", 0.14, 1.1),
            ("ironjetpacks:silver", 0.15, 1.3),
            ("ironjetpacks:steel", 0.155, 1.5),
            ("ironjetpacks:electrum", 0.17, 1.6),
            ("ironjetpacks:invar", 0.15, 1.5),
            ("ironjetpacks:platinum", 0.193, 1.8),
        ];
        assert_eq!(TIERS.len(), expected.len());
        for (tier, (id, speed_side, sprint_speed)) in TIERS.iter().zip(expected) {
            assert_eq!(tier.id, id, "tier id at {id}");
            assert_eq!(tier.speed_side, speed_side, "speedSide of {id}");
            assert_eq!(tier.sprint_speed, sprint_speed, "sprintSpeed of {id}");
        }
        assert_eq!(IRON.speed_side, 0.14);
        assert_eq!(IRON.sprint_speed, 1.1);
    }

    #[test]
    fn forward_pushes_along_facing_at_speed_side() {
        // Yaw 0 faces south (+z): forward is (0, speedSide).
        // `PlayerTickHandler.java:73-75` + the pin's moveRelative rotation.
        let south = step(&IRON, state(1_000), horizontal_input(0.0), 0.0);
        assert_eq!(push_xz(south), [0.0, 0.14]);
        assert_eq!(velocity(south), 0.3, "vertical thrust is unchanged");
        // Yaw 90 faces west (-x).
        let west = push_xz(step(&IRON, state(1_000), horizontal_input(90.0), 0.0));
        assert!(west[0] < -0.139 && west[0] > -0.141, "west push {west:?}");
        assert!(west[1].abs() < 1e-9, "west push has no z drift {west:?}");
        // Yaw 180 faces north (-z).
        let north = push_xz(step(&IRON, state(1_000), horizontal_input(180.0), 0.0));
        assert!(
            north[1] < -0.139 && north[1] > -0.141,
            "north push {north:?}"
        );
    }

    #[test]
    fn back_left_and_right_push_at_their_upstream_factors() {
        // `PlayerTickHandler.java:77-87`: back −0.8·speedSideways,
        // left +speedSideways (x), right −speedSideways (x), before yaw.
        let mut back = horizontal_input(0.0);
        back.forward = false;
        back.back = true;
        let back_push = push_xz(step(&IRON, state(1_000), back, 0.0));
        assert!(
            back_push[0] == 0.0 && (back_push[1] + 0.112).abs() < 1e-12,
            "back push {back_push:?}"
        );
        let mut left = horizontal_input(0.0);
        left.forward = false;
        left.left = true;
        assert_eq!(push_xz(step(&IRON, state(1_000), left, 0.0)), [0.14, 0.0]);
        let mut right = horizontal_input(0.0);
        right.forward = false;
        right.right = true;
        assert_eq!(push_xz(step(&IRON, state(1_000), right, 0.0)), [-0.14, 0.0]);
    }

    #[test]
    fn sprint_multiplies_the_forward_push_by_sprint_speed() {
        // `PlayerTickHandler.java:70`: sprinting forward travels at
        // speedSideways · sprintSpeed (iron 0.14 × 1.1, diamond 0.19 × 1.8).
        let mut input = horizontal_input(0.0);
        input.sprint = true;
        let iron = push_xz(step(&IRON, state(1_000), input, 0.0));
        assert!((iron[1] - 0.154).abs() < 1e-12, "iron sprint push {iron:?}");
        let diamond_tier = tier_by_id("ironjetpacks:diamond").expect("diamond tier");
        let flown = push_xz(step(&diamond_tier, state(1_000_000), input, 0.0));
        assert!(
            (flown[1] - 0.342).abs() < 1e-12,
            "diamond sprint push {flown:?}"
        );
        // Sprint does not multiply sideways flight (`:81-87` use the plain
        // sideways speed even while sprinting).
        let mut left = horizontal_input(0.0);
        left.forward = false;
        left.left = true;
        left.sprint = true;
        assert_eq!(push_xz(step(&IRON, state(1_000), left, 0.0)), [0.14, 0.0]);
    }

    #[test]
    fn crouching_halves_the_sideways_speed() {
        // `PlayerTickHandler.java:69`: crouching halves speedSide before
        // throttle and the sprint multiplier.
        let mut input = horizontal_input(0.0);
        input.crouching = true;
        assert_eq!(push_xz(step(&IRON, state(1_000), input, 0.0)), [0.0, 0.07]);
    }

    #[test]
    fn throttle_scales_sideways_once_and_forward_twice_as_upstream() {
        // `PlayerTickHandler.java:69-70`: speedSideways already carries
        // throttle, and speedForward multiplies it again. Preserved
        // upstream quirk: at the default throttle 1.0 both are equal.
        let mut slowed = state(1_000);
        slowed.throttle = 0.5;
        let forward = push_xz(step(&IRON, slowed, horizontal_input(0.0), 0.0));
        assert!(
            (forward[1] - 0.035).abs() < 1e-12,
            "throttled forward {forward:?}"
        );
        let mut left = horizontal_input(0.0);
        left.forward = false;
        left.left = true;
        assert_eq!(push_xz(step(&IRON, slowed, left, 0.0)), [0.07, 0.0]);
    }

    #[test]
    fn no_horizontal_input_pushes_nothing_and_vertical_is_unchanged() {
        let step = step(&IRON, state(1_000), input(true), 0.0);
        assert_eq!(step.velocity_xz, None);
        assert_eq!(velocity(step), 0.3);
    }

    #[test]
    fn an_empty_tank_pushes_nothing_horizontally() {
        let empty = step(&IRON, state(0), horizontal_input(0.0), 0.0);
        assert_eq!(empty.velocity_xz, None);
        assert_eq!(empty.velocity_y, None);
        // The tick that empties the tank does not thrust at all (:51).
        let last = step(&IRON, state(100), horizontal_input(0.0), 0.0);
        assert_eq!(last.velocity_xz, None);
        assert_eq!(last.velocity_y, None);
    }

    #[test]
    fn fall_flying_pushes_nothing_horizontally_but_still_thrusts_vertically() {
        // `PlayerTickHandler.java:72`: no sideways move while fall-flying.
        let mut input = horizontal_input(0.0);
        input.fall_flying = true;
        let step = step(&IRON, state(1_000), input, 0.0);
        assert_eq!(step.velocity_xz, None);
        assert_eq!(velocity(step), 0.3);
    }

    #[test]
    fn hover_flight_still_pushes_horizontally() {
        // Upstream's horizontal block sits inside the same gate as the
        // hover vertical (`:51-88`): hover airborne with no ascend key
        // still travels sideways.
        let mut hovered = state(1_000);
        hovered.hover = true;
        let mut input = horizontal_input(0.0);
        input.up = false;
        input.on_ground = false;
        let step = step(&IRON, hovered, input, 0.0);
        assert_eq!(push_xz(step), [0.0, 0.14]);
        assert_eq!(velocity(step), -0.075);
    }

    #[test]
    fn the_guest_flags_carry_forward_back_left_and_right() {
        // Pin protocol `play.rs:1466`: forward 1, backward 2, left 4,
        // right 8 (jump 16 / shift 32 / sprint 64 below).
        assert_eq!(FLAG_FORWARD, 1);
        assert_eq!(FLAG_BACK, 2);
        assert_eq!(FLAG_LEFT, 4);
        assert_eq!(FLAG_RIGHT, 8);
        assert_eq!(
            input_from_flags(1 | 4),
            Flags {
                forward: true,
                left: true,
                ..Flags::default()
            }
        );
        assert_eq!(
            input_from_flags(2 | 8 | FLAG_JUMP),
            Flags {
                forward: false,
                back: true,
                left: false,
                right: true,
                up: true,
                down: false,
                sprint: false,
            }
        );
    }

    #[test]
    fn engine_sound_wanted_mirrors_is_flying() {
        // `JetpackUtils.isFlying` (:23-42), gated in the client handler by
        // `ENABLE_JETPACK_SOUNDS` (default true, `ModConfigs.java:28`).
        let base = (false, true, true, true, false, false, true);
        let wanted = |spectator, equipped, engine_on, fuel_ok, hovering, airborne, holding_up| {
            engine_sound_wanted(
                spectator, equipped, engine_on, fuel_ok, hovering, airborne, holding_up,
            )
        };
        assert!(wanted(
            base.0, base.1, base.2, base.3, base.4, base.5, base.6
        ));
        assert!(!wanted(
            true, base.1, base.2, base.3, base.4, base.5, base.6
        ));
        assert!(!wanted(
            base.0, false, base.2, base.3, base.4, base.5, base.6
        ));
        assert!(!wanted(
            base.0, base.1, false, base.3, base.4, base.5, base.6
        ));
        assert!(!wanted(
            base.0, base.1, base.2, false, base.4, base.5, base.6
        ));
        // Hovering: airborne is the trigger, the jump key is not consulted.
        assert!(wanted(base.0, base.1, base.2, base.3, true, true, false));
        assert!(!wanted(base.0, base.1, base.2, base.3, true, false, true));
        // Not hovering: the ascend key is the trigger.
        assert!(!wanted(base.0, base.1, base.2, base.3, false, true, false));
    }

    #[test]
    fn nozzle_offsets_match_upstream_exhaust() {
        // `JetpackClientHandler.java:33-44`: offsets (±0.18, −0.90, −0.30)
        // rotated by body yaw; crouching adds (−0.10 y, −0.30 z).
        let [left, right] = nozzle_offsets(0.0, false);
        assert_eq!(left, [-0.18, -0.90, -0.30]);
        assert_eq!(right, [0.18, -0.90, -0.30]);
        let [sneak_left, sneak_right] = nozzle_offsets(0.0, true);
        assert_eq!(sneak_left, [-0.18, -1.00, -0.60]);
        assert_eq!(sneak_right, [0.18, -1.00, -0.60]);
        // Yaw 90 rotation (`living_air.rs` moveRelative form).
        let [turned_left, turned_right] = nozzle_offsets(90.0, false);
        assert!((turned_left[0] - 0.30).abs() < 1e-9 && (turned_left[2] + 0.18).abs() < 1e-9);
        assert!((turned_right[0] - 0.30).abs() < 1e-9 && (turned_right[2] - 0.18).abs() < 1e-9);
    }

    #[test]
    fn exhaust_emits_only_while_thrusting() {
        // Two nozzles × (flame + smoke), one particle each per thrust tick
        // (`JetpackClientHandler.java:39-44`); nothing while idle.
        assert_eq!(exhaust_count(true), 1);
        assert_eq!(exhaust_count(false), 0);
    }

    #[test]
    fn upgrade_target_accepts_predecessor_tiers() {
        // Gap 6a carry-over gate: the upgrade recipe for a tier accepts any
        // centre jetpack of numeric tier − 1 (`JetpackTierIngredient` test:
        // `jetpack.tier == this.tier`); the wood→copper and copper→iron
        // crafts the harness drives are the two in-game cases.
        let target =
            |recipe: &str, centre: Option<&str>| upgrade_target(recipe, centre).map(|tier| tier.id);
        assert_eq!(
            target("ironjetpacks:copper_jetpack", Some("ironjetpacks:wood")),
            Some("ironjetpacks:copper")
        );
        assert_eq!(
            target("ironjetpacks:iron_jetpack", Some("ironjetpacks:stone")),
            Some("ironjetpacks:iron")
        );
        assert_eq!(
            target("ironjetpacks:iron_jetpack", Some("ironjetpacks:copper")),
            Some("ironjetpacks:iron")
        );
        // A legacy stack with no tier component resolves to iron (numeric
        // 2), so it is a predecessor for gold (numeric 3).
        assert_eq!(
            target("ironjetpacks:gold_jetpack", None),
            Some("ironjetpacks:gold")
        );
    }

    #[test]
    fn upgrade_target_refuses_wrong_centre_and_non_upgrades() {
        // Wrong numeric tier in the centre crafts nothing (the harness's
        // wrong-centre control), a self-craft has no predecessor tier, and
        // creative has no recipes upstream (null material).
        assert_eq!(
            upgrade_target("ironjetpacks:iron_jetpack", Some("ironjetpacks:wood")),
            None
        );
        assert_eq!(
            upgrade_target("ironjetpacks:wood_jetpack", Some("ironjetpacks:wood")),
            None
        );
        assert_eq!(
            upgrade_target("ironjetpacks:copper_jetpack", Some("ironjetpacks:stone")),
            None
        );
        assert_eq!(
            upgrade_target("ironjetpacks:copper_jetpack", Some("ironjetpacks:bogus")),
            None
        );
        assert_eq!(
            upgrade_target("ironjetpacks:cell", Some("ironjetpacks:wood")),
            None
        );
        assert_eq!(
            upgrade_target("minecraft:oak_planks", Some("ironjetpacks:wood")),
            None
        );
        assert_eq!(
            upgrade_target(
                "ironjetpacks:creative_jetpack",
                Some("ironjetpacks:emerald")
            ),
            None
        );
    }

    #[test]
    fn client_config_defaults_to_both_on_and_round_trips() {
        // Upstream CLIENT defaults: jetpackSounds and jetpackParticles
        // both define true (`ModConfigs.java:28,31`).
        let default = ClientConfig::default();
        assert!(default.jetpack_sounds && default.jetpack_particles);
        let text = format_client_config(&default);
        assert!(text.contains("jetpackSounds = true"), "{text}");
        assert!(text.contains("jetpackParticles = true"), "{text}");
        assert_eq!(parse_client_config(&text), default);
    }

    #[test]
    fn client_config_parses_toggles_and_ignores_the_rest() {
        let text = "# Iron Jetpacks client settings.\n\
                    [General]\n\
                    jetpackSounds = false\n\
                    jetpackParticles=false # off\n\
                    advancedTooltips = false\n\
                    jetpackSounds = maybe\n";
        // The malformed last sound line is ignored, keeping false.
        assert_eq!(
            parse_client_config(text),
            ClientConfig {
                jetpack_sounds: false,
                jetpack_particles: false,
                ..ClientConfig::default()
            }
        );
        // Missing keys keep upstream's defaults; sections and spacing do
        // not matter to the parser.
        assert!(!parse_client_config("[HUD]\nenable = false\n").hud_enabled);
        assert_eq!(parse_client_config(""), ClientConfig::default());
    }

    #[test]
    fn parse_config_query_command() {
        assert_eq!(parse("ironjetpacks config"), Action::ConfigQuery);
        assert_eq!(parse("ironjetpacks config extra"), Action::Bad);
    }

    #[test]
    fn numeric_tiers_match_the_recipe_table() {
        // The numeric tiers are the recipe generation table's
        // (`tools/gen_recipes.py` TIERS, from `ModJetpacks.java:10-24`):
        // wood 0; stone/copper 1; iron/bronze/silver 2;
        // gold/steel/electrum/invar 3; diamond/platinum 4; emerald 5.
        // Creative is declared but unnumbered there (no recipes).
        assert_eq!(numeric_tier("ironjetpacks:wood"), Some(0));
        assert_eq!(numeric_tier("ironjetpacks:copper"), Some(1));
        assert_eq!(numeric_tier("ironjetpacks:iron"), Some(2));
        assert_eq!(numeric_tier("ironjetpacks:emerald"), Some(5));
        assert_eq!(numeric_tier("ironjetpacks:creative"), None);
        assert_eq!(numeric_tier("ironjetpacks:bogus"), None);
    }

    // ---- HUD slice (upstream `client/handler/HudHandler.java`) ----

    #[test]
    fn hud_layout_places_the_six_presets() {
        // Preset 1 (upstream default): (10, height/2), text on the right.
        let p = hud_layout(1280, 720, 1, 0, 0, 0.0).expect("preset 1");
        assert_eq!(p.side, HudSide::Left);
        assert!((p.text_x - 16.0).abs() < 1e-4, "{}", p.text_x);
        assert!((p.bar[0] - 4.06).abs() < 1e-4, "{}", p.bar[0]);
        assert!((p.bar[1] - 334.26).abs() < 1e-4, "{}", p.bar[1]);
        assert!((p.bar[2] - 9.24).abs() < 1e-4);
        assert!((p.bar[3] - 51.48).abs() < 1e-4);
        // Preset 0: top left.
        let p0 = hud_layout(1280, 720, 0, 0, 0, 0.0).unwrap();
        assert_eq!(p0.side, HudSide::Left);
        assert!((p0.bar[0] - 4.06).abs() < 1e-4);
        assert!((p0.bar[1] - 4.26).abs() < 1e-4);
        // Preset 5: bottom right, text on the left.
        let p5 = hud_layout(1280, 720, 5, 0, 0, 0.0).unwrap();
        assert_eq!(p5.side, HudSide::Right);
        assert!((p5.bar[0] - 1266.06).abs() < 1e-4);
        assert!((p5.bar[1] - 664.26).abs() < 1e-4);
        assert!((p5.text_x - 1264.0).abs() < 1e-4);
        // Offsets move the anchor on both axes.
        let off = hud_layout(1280, 720, 0, 5, -7, 0.0).unwrap();
        assert!((off.bar[0] - 9.06).abs() < 1e-4);
        assert!((off.bar[1] - (-2.74)).abs() < 1e-4);
        // An out-of-range preset draws nothing.
        assert!(hud_layout(1280, 720, 6, 0, 0, 0.0).is_none());
        assert!(hud_layout(1280, 720, -1, 0, 0, 0.0).is_none());
    }

    #[test]
    fn hud_layout_slides_toward_its_edge() {
        let left = hud_layout(1280, 720, 0, 0, 0, 0.5).unwrap();
        assert!(
            (left.bar[0] - (4.06 - 35.0)).abs() < 1e-2,
            "{}",
            left.bar[0]
        );
        let right = hud_layout(1280, 720, 3, 0, 0, 0.5).unwrap();
        assert!(
            (right.bar[0] - (1266.06 + 35.0)).abs() < 1e-2,
            "{}",
            right.bar[0]
        );
        // The vertical anchor does not slide.
        assert!((right.bar[1] - 4.26).abs() < 1e-4);
    }

    #[test]
    fn hud_layout_matrix_preset_two_with_offsets() {
        // Preset 2 (bottom left) with the offsets and at rest: the anchor is
        // (10 + 7, height - 30 - 5) and the bar blits 18/-78 texels at 0.33.
        let p = hud_layout(1280, 720, 2, 7, -5, 0.0).expect("preset 2");
        assert_eq!(p.side, HudSide::Left);
        assert!((p.bar[0] - 11.06).abs() < 1e-4, "{}", p.bar[0]);
        assert!((p.bar[1] - 659.26).abs() < 1e-4, "{}", p.bar[1]);
        assert!((p.bar[2] - 9.24).abs() < 1e-4);
        assert!((p.bar[3] - 51.48).abs() < 1e-4);
        assert!((p.text_x - 23.0).abs() < 1e-4, "{}", p.text_x);
        assert!((p.text_y - 664.0).abs() < 1e-4, "{}", p.text_y);
    }

    #[test]
    fn hud_layout_slide_is_seventy_gui_pixels() {
        // Upstream `getOffset` slides 70 units before the pose is applied and
        // the 0.33 pose scales them back, so the bar moves 70 GUI pixels at
        // full progress (not 70 / 0.33).
        let rest = hud_layout(1280, 720, 0, 0, 0, 0.0).unwrap();
        let half = hud_layout(1280, 720, 0, 0, 0, 0.5).unwrap();
        let hidden = hud_layout(1280, 720, 0, 0, 0, 1.0).unwrap();
        assert!(
            (half.bar[0] - (rest.bar[0] - 35.0)).abs() < 1e-4,
            "{}",
            half.bar[0]
        );
        assert!(
            (hidden.bar[0] - (rest.bar[0] - 70.0)).abs() < 1e-4,
            "{}",
            hidden.bar[0]
        );
        let right = hud_layout(1280, 720, 5, 0, 0, 1.0).unwrap();
        assert!(
            (right.bar[0] - (1266.06 + 70.0)).abs() < 1e-4,
            "{}",
            right.bar[0]
        );
    }

    #[test]
    fn hud_bar_height_scales_with_charge() {
        // Upstream truncates the texture-space height first:
        // (int)(i * 156 / j), then the 0.33 pose scale.
        assert!((hud_bar_height(400_000, 800_000) - 25.74).abs() < 1e-4);
        assert!((hud_bar_height(0, 800_000) - 0.0).abs() < 1e-4);
        assert!((hud_bar_height(800_000, 800_000) - 51.48).abs() < 1e-4);
        assert!((hud_bar_height(900_000, 800_000) - 51.48).abs() < 1e-4);
        assert!((hud_bar_height(100, 0) - 0.0).abs() < 1e-4);
        assert!((hud_bar_height(1, 800_000) - 0.0).abs() < 1e-4);
    }

    #[test]
    fn hud_fuel_text_matches_upstream_units() {
        assert_eq!(hud_fuel_text(950), "950 FE");
        assert_eq!(hud_fuel_text(1_500), "1k FE");
        assert_eq!(hud_fuel_text(1_000_000), "1M FE");
        assert_eq!(hud_fuel_text(2_500_000), "2.5M FE");
        assert_eq!(hud_fuel_text(1_200_000_000), "1.2G FE");
        assert_eq!(hud_fuel_text(0), "0 FE");
    }

    #[test]
    fn hud_animation_approaches_its_target_and_clamps() {
        assert!((hud_animation_step(0.0, true, 0.1) - 0.1).abs() < 1e-9);
        assert!((hud_animation_step(0.5, false, 0.1) - 0.4).abs() < 1e-9);
        assert!((hud_animation_step(0.05, false, 0.1) - 0.0).abs() < 1e-9);
        assert!((hud_animation_step(0.95, true, 0.1) - 1.0).abs() < 1e-9);
        assert!((hud_animation_step(1.0, false, 1.0) - 0.0).abs() < 1e-9);
    }

    #[test]
    fn hud_toggle_follows_the_engine_toggle_shape() {
        assert!(!hud_toggle(true, None));
        assert!(hud_toggle(false, None));
        assert!(hud_toggle(false, Some(true)));
        assert!(hud_toggle(true, Some(true)));
        assert!(!hud_toggle(true, Some(false)));
    }

    #[test]
    fn parse_hud_command() {
        assert_eq!(parse("ironjetpacks hud"), Action::ToggleHud);
        assert_eq!(parse("ironjetpacks hud on"), Action::SetHud(true));
        assert_eq!(parse("ironjetpacks hud off"), Action::SetHud(false));
        assert_eq!(parse("ironjetpacks hud maybe"), Action::Bad);
        assert_eq!(parse("ironjetpacks hud on extra"), Action::Bad);
    }

    #[test]
    fn hud_config_keys_round_trip() {
        let text = "[HUD]\nenable = false\nposition = 3\noffsetX = -4\noffsetY = 6\n\
                    animationSpeed = 0.5\nshowOverChat = true\n";
        let config = parse_client_config(text);
        assert!(!config.hud_enabled);
        assert_eq!(config.hud_position, 3);
        assert_eq!(config.hud_offset_x, -4);
        assert_eq!(config.hud_offset_y, 6);
        assert!((config.hud_animation_speed - 0.5).abs() < 1e-9);
        assert!(config.hud_show_over_chat);
        assert_eq!(parse_client_config(&format_client_config(&config)), config);
    }

    #[test]
    fn hud_config_values_are_clamped_and_malformed_kept() {
        let config =
            parse_client_config("[HUD]\nposition = 9\nanimationSpeed = 4.0\noffsetX = nope\n");
        assert_eq!(config.hud_position, 5);
        assert!((config.hud_animation_speed - 1.0).abs() < 1e-9);
        assert_eq!(config.hud_offset_x, 0);
        let defaults = ClientConfig::default();
        assert!(defaults.hud_enabled);
        assert_eq!(defaults.hud_position, 1);
        assert_eq!(defaults.hud_offset_x, 0);
        assert_eq!(defaults.hud_offset_y, 0);
        assert!((defaults.hud_animation_speed - 0.1).abs() < 1e-9);
        assert!(!defaults.hud_show_over_chat);
        // Negative offset parses; a negative position clamps to 0.
        let negative = parse_client_config("[HUD]\nposition = -2\noffsetY = -9\n");
        assert_eq!(negative.hud_position, 0);
        assert_eq!(negative.hud_offset_y, -9);
    }
}
