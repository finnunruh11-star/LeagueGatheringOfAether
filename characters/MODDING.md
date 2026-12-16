# Making characters

Every folder in `characters/` that contains a `character.json` is a playable character.
Copy an existing folder (e.g. `fih`), rename it, edit the JSON, then press
**Reload content** in the main menu (or restart). Problems (typos, unknown effect types,
bad JSON) are listed on the menu/lobby screen with the file and line.

When you host, your characters are sent to everyone who joins - friends don't need the files.

```
my_character/
  character.json        required
  portrait.png          optional (lobby + HUD)
  spritesheet.png       optional (see "Sprites")
  abilities/zap.json    optional: abilities can live in their own files
  anything.png/.ogg     sprites for projectiles/summons, icons, sounds
```

Lines starting with `//` are treated as comments.

## character.json

```jsonc
{
  "name": "Ember", "title": "The Pyromaniac", "description": "...",
  "color": "#ff7a2f",                       // placeholder body color
  "gameplay_radius": 65,                                 // circular combat hitbox, in world units
  "pathing_radius": 35,                                  // terrain collider and body separation
  "selection_radius": 100,                               // mouse targeting circle, before input tolerance
  "stats": { "max_hp": 560, "attack_range": 480, ... },   // see Stats
  "per_level": { "max_hp": 70, "ability_power": 12 },     // added every level up
  "attack": { "ranged": true, "projectile_speed": 950, "projectile_color": "#ffb347",
              "projectile_size": 7, "projectile_sprite": "bolt.png", "on_hit": [ ...effects ] },
  "passive": { "name": "...", "short_description": "...", "description": "...", "icon": "p.png", "triggers": [ ... ] },
  "abilities": { "q": { ... }, "w": "fireball", "e": { ... }, "r": { ... } }
}
```

A string ability (`"w": "fireball"`) loads `abilities/fireball.json`.
Names can be long: the scoreboard gives a long champion name a row of its own and the lobby wraps it,
so it is always shown in full.

Optional `attack` keys (numbers or expressions, checked when each attack starts):
`damage` replaces the attack's damage (default: your AD), e.g. `"0.6 * ad + 0.3 * ap"`;
`damage_type` "physical" (default) / "magic" / "true" (or an expression returning one);
`pierce` (true or an expression) also hits every enemy in a line behind the target for the same damage
(no on-hit), `pierce_range` 350 long and `pierce_width` 60 wide; `pierce_silent` (true) draws that line without
its sound, for an attack that brings its own; `pierce_line` (false) doesn't draw it at all - the attack's `on_hit`
effects can draw their own (their context has `pierced` true and `pierce_range`).
`projectile_look` (a name a character kit registered with `Kits.add_look`): the shot is drawn by the kit instead
of as an orb with a trail (Clorinde's `clorinde_shot`).
A `buff` can swap your basic attack for its duration (see `buff`'s `attack`).
`leap` (true): a melee attack started from further away than melee range jumps to the target (across walls)
and lands when it arrives, at `leap_speed` (1800) - e.g. a buff `"attack": {"leap": true}` with `"add":
{"attack_range": 275}` (XxTheRealShadowSniperKing2(FirstWasTaken)xX's R).

Attack feel (optional, numbers; all visual except `windup_ratio`) - Link's sword uses them:
- `windup_ratio`: the share of each attack spent winding up (default 0.32 for champions, 0.4 for others;
  0.05-0.9). Lower = a snappier swing that lands sooner.
- `lunge`: `{"max": 45, "max_vertical": 75, "bite": 12}` (or just a number): during the windup the sprite (never
  the unit) leans toward the target, only as far as the weapon tip (the attack clip's `sword_tip` socket, see
  Sprites) needs to reach `bite` px into its body; at most `max` px sideways, `max_vertical` up/down. It springs
  back after the hit. For melee attackers whose art is shorter than their attack range.
- `hitstop`: seconds both poses freeze on a hit (crits 35% longer); `punch`: px the camera of the attacker's
  player is kicked along the swing (and a hit player's, a bit less) instead of shaken.
- `knock`: px the victim's sprite is shoved by the hit (at least this; big hits shove more).
- `impact`: `"contact"` (a white-hot pinpoint and sparks where the weapon tip meets the victim's body) or
  `"contact_big"`, or any vfx name below. Pair it with `"hit_vfx": "none"` for weapon-true hits.

A `damage` effect takes `knock` and `impact` the same way (Link's Q strikes).

### Stats
Percent stats are fractions (`0.3` = 30%). Regen is per second.

| stat | default | notes |
|---|---|---|
| `max_hp`, `hp_regen` | 650, 1.5 | `hp_regen_percent` adds a % of base regen (items) |
| `max_mana`, `mana_regen` | 0, 0 | **0 mana = manaless**: abilities are free. `mana_regen_percent` like above |
| `attack_damage`, `ability_power` | 60, 0 | |
| `attack_speed` | 0.8 | base attacks/second; final = base + `attack_speed_ratio` * `bonus_attack_speed`, capped at `attack_speed_cap` 2.5 |
| `attack_speed_ratio` | base AS | attacks/second gained per +100% bonus attack speed; defaults to the character's original base AS, independently of later flat AS changes |
| `attack_range` | 125 | melee ~70-125, ranged ~450-550 |
| `move_speed` / `move_speed_bonus` | 330 / 0 | flat world units/s / percent. Positive raw speeds below 220 and speeds above 415 are soft-capped; zero stays zero. |
| `armor`, `magic_resist` | 20, 30 | reduce physical / magic damage (100 = half). True damage ignores both |
| `crit_chance`, `crit_damage` | 0, 1.75 | basic attacks crit for 175% damage |
| `ability_haste` | 0 | cooldown = base × 100 / (100 + haste) |
| `lethality`, `armor_pen` | 0, 0 | flat (60-100% effective by level) / percent armor ignored |
| `magic_pen`, `magic_pen_percent` | 0, 0 | flat / percent magic resist ignored |
| `lifesteal`, `omnivamp` | 0, 0 | heal % of basic-attack (and on-hit) damage / of all damage |
| `heal_power`, `heal_received` | 0, 0 | boosts heals & shields you give / receive |
| `heal_to_bond` | 0 | while above 0, healing you receive restores no HP; you gain that fraction of it as Bond of Life instead |
| `tenacity`, `slow_resist` | 0, 0 | shortens stuns/roots/silences/slows / weakens slows |
| `size`, `damage_mult`, `damage_taken_mult`, `cooldown_mult` | 1 | fun multipliers (0.5 cooldown_mult = half cooldowns) |
| `vision` | 1350 | sight radius for fog of war (minions 650, turrets 1095, summons 600) |
| `summoner_haste` | 0 | like ability haste, for summoner spells |
| `ghost` | 0 | above 0: walk through other units (Ghost; e.g. a buff `"add": {"ghost": 1}`) |
| `phase_walls` | 0 | above 0: walk straight through terrain (Sniff's Black 9 out of combat) |

`per_level` stats define growth (defaults: +100 HP, +3.5 AD, +2 armor, +1 MR, +0.12 regen,
+8 AP, +2.5% attack speed). Each new level applies `0.65 + 0.035 * new_level` times the
listed growth, averaging the listed value over levels 2 through **18**. Champions level up to
**21**; levels 19-21 only give stats (no skill points).
All stats can be changed temporarily with the `buff` effect.

### Abilities
```jsonc
{
  "name": "Fireball", "short_description": "Hurl an exploding fireball.",
  "description": "The explosion deals 70/105/140/175/210 + 70% AP magic damage.", "icon": "fireball.png",
  "cooldown": [8, 7.5, 7, 6.5, 6],   // number, per-rank list, or expression
  "cost": [50, 55, 60, 65, 70],      // mana (ignored for manaless champions)
  "cost_type": "mana",               // or "health" (pay HP instead)
  "targeting": "direction",          // direction | point | self | unit | ally | champion
  "range": 900,
  "cast_time": 0,                    // windup in seconds before effects; 0 is instant
  "start_effects": [ ... ],          // optional: run when a cast_time starts (e.g. a warning marker)
  "cancels_attacks": false,          // true: can always be cast, even as a basic attack is about to land (that attack is lost)
  "cast_on_release": false,          // true: holding the key shows the range, releasing casts (a tap casts at once), even in quick cast mode
  "effects": [ ... ]
}
```
- `vector`: two points, like Viktor's E. Pressing the key sets the first point (the cursor, pulled in to
  `range`), releasing it sets the second one, which only gives the direction. Effects see the first point as
  `pos` and the direction as the aim (`dir`); without a second point the line runs on away from the caster.
  Only the caster's own aiming indicator shows the points: a lane `vector_length` (800) long and `vector_width`
  (100) wide. See `wynn/` (Q).
- `direction`: skillshot toward the cursor (aimed further than `range`, it still flies `range`).
  `point`: ground target. `self`: centered on you. `unit`: enemy under the cursor. `ally`: ally
  (or you) under the cursor. `champion`: any champion under the cursor - an ally, you, or an enemy you
  can see (Nad's R); tell them apart with `"if": "ally"` / `"t_self"`. `"structures": true` lets
  `unit`/`ally` target towers too (Teleport).
- Ranges work like League's: basic attacks reach `attack_range` between the two gameplay edges, but
  `unit`/`ally`/`champion` spells reach `range` from your center to the target's center.
- Out of range, `unit`/`ally`/`champion` spells and `point` spells walk you into range and then cast (League's
  "move to cast"); another order cancels that. `point` spells that move you (a `dash`, `teleport`,
  `blink` or `swap` effect, like Flash) instead go off right away, clamped to `range`. Override with
  `"approach": true` / `false` on the ability.
- At the top level of an ability, the *target* is **you** (except `unit`/`ally`/`champion` abilities),
  so `{"type": "shield"}` shields yourself. Inside projectiles/areas/zones the target is whoever got hit.
- Instant summoner spells (Flash...) can be used while an ability's `cast_time` runs: the ability then
  goes off from where you landed, aimed the same way (a `point` target moves along with you).

Players hold Q/W/E/R to see the range indicator and release to cast.

Champion select and in-match hover show `short_description`. Holding **Shift** shows
`description` with cooldown, cost and range where applicable. Use `description` for damage
formulas, durations and other details. Both fields work on passives, abilities and recasts.
If `short_description` is omitted, the normal view keeps using `description`.
Any `{expression}` in either text is replaced by its current value (your stats, the ability's
rank), e.g. `"deals {[40, 45, 50][rank - 1] + 0.4 * ap} (AP) magic damage"`. Champion select
shows the rank-1 value without items.
Text between `{?condition}` and `{/?}` is only shown while the condition is true, e.g.
`"{?counter('takedowns') >= 3}\n3 takedowns: crits from behind.{/?}"` (an upgrade that unlocks later).

More ability keys:
- `"requires": "not in_combat"` - an expression that must be true to cast the ability (like on item actives).
- `"interrupt_cooldown": 3` - stun, knockback, suppression and the like cancel the cast time;
  the mana stays spent and the ability goes on this cooldown instead of its full one.
- `"uninterruptible": true` - crowd control doesn't cancel the cast time (only death does).
- `"show_windup": false` - no ring and arrow on the ground during the `cast_time`: for short wind-ups that the
  cast animation shows by itself (Clorinde's abilities). Bots still see the cast.
- `"cast_fx": false` - no generic pulse (a ring and rising sparks around the caster) when it goes off, and no click
  when its key is pressed: for abilities that bring their own effects and sounds (Clorinde's).
- `"cast_anim": false` - skip the default sprite action on an instant cast (Yareli's Overdrive plays its own flash).
- `"hide_aim": true` - the caster doesn't turn toward the target and the cast-time arrow doesn't point at it, so
  enemies can't tell where it goes (Wynn's E).
- `"manual_recast": true` - casting doesn't open the `recast` by itself; a character kit opens it.
- `"cooldown_min": 10` - ability haste (and cooldown cuts like Shojin's) can't take the cooldown below this.
- `"cooldown_delay": 6` - the cooldown only starts this many seconds after the cast (a buff that has to end
  first, Null's W); the tooltip shows the cooldown without it.
- `"allies_too": true` (on a `unit` ability) - it may also target allied units, never yourself (Lilly's R). Use the
  context variable `ally` in effect `if`s to split what enemies and allies get.
- `"target_if": "t_champion or t_epic"` - an expression the target must pass (`t_*` variables see the target,
  e.g. `t_champion`, `t_epic`, `t_self`). The cursor picks the nearest unit that passes.
- `"press_cast": true` - the ability casts the moment its key goes down, in every cast mode, and releasing the
  key sends the `slot_release` command `[slot, cursor position]` to the host. Meant for a kit that runs the slot
  itself (see the `cast_slot` hook): Lilly's W shows two cards on press and picks one on release.
- `"buffer": 0.3` - a press up to this many seconds before the ability is ready (its cooldown, another cast or
  an attack in the way) is kept and cast as soon as possible. Standard abilities default to 0.25 seconds; set
  `"buffer": 0` to disable it for an ability.
- `"while_cc": true` - castable while stunned, rooted, pinned, silenced, taunted or asleep (not airborne, in
  stasis, busy, suppressed or under `no_cast`), e.g. a cleanse (Link's Fairy Bottle).
- `"during_dash": true` - castable during your own dashes (Link's strikes and Light Arrow in mid-leap).
- `"anim": "q1"` - the sprite clip the cast plays instead of `cast_q` (a list takes turns). Lets recast chains
  and variants each have their own animation.
- `"indicator": {"shape": "cone", "radius": 310, "angle": 130}` - the aiming indicator, for abilities made of
  kit effects the game can't guess it from: `shape` "line" (`width`), "cone" (`radius`, `angle`), "circle"
  (`radius`, at the target point), "self" (`radius` around you) or "dash" (`length`, `radius`). The radius
  can be an expression (`"340 + 90 * charge"`).

#### Recasts
Give an ability a `"recast": { ... }` (any ability keys) to make it castable again for a while:
after casting, the slot turns into the recast for `window` seconds (default 3) - or, with
`"status": "id"`, for as long as you have that status (apply it in the ability's effects) - up to
`charges` times (default 1, `0` = unlimited). Each recast uses its own `cooldown` (default 0.5), also
before the first one. The ability's full cooldown starts when the recast ends (time up, status gone,
no charges left or death). The HUD shows the recast's name with a draining bar. See `clorinde/`.
A recast with `"ignore_cooldown": true` can be cast while the slot is on cooldown and leaves that
cooldown running (Ava's "WEAPON", see `ava/`).

**Recast chains:** `"recast": [ {...}, {...} ]` (a list) makes a combo: each recast casts the next entry
(Link's Quick Slash -> Reverse Slash -> Spin Attack). One recast per entry (unless `charges` says otherwise);
each entry starts its own `window` (default: the first entry's) and its own `cooldown` gap; after the last
entry the full cooldown starts. Animations: give each entry its own `anim` (see below), or use
`cast_q_recast` for all of them. Tooltips list every stage.

#### Charged abilities
`"charge": {"min": 0.4, "max": 1.5, "auto": 3, "slow": 0.4, "anim_set": "bow", "cancel_refund": 0.75,
"interrupt_cooldown": 25}` on an ability (or on one entry of a recast chain) makes it a hold-and-release
ability: pressing the key starts charging (`slow` = move-speed loss, no basic attacks or other abilities,
the optional animation set while it lasts), releasing fires it. The expression variable `charge` (0 to 1,
reached after `max` seconds) is set for its formulas, so `"range": "1500 + 1500 * charge"` or
`"amount": "100 + 100 * charge"` grow with it (the aiming indicator and a charge bar follow). A release
before `min` seconds fires as soon as `min` is reached; it fires on its own after `auto` seconds. The cooldown
starts when charging starts; the **Stop** key cancels and gives back `cancel_refund` of it; stuns,
silences, knock-ups and the like interrupt it and set the cooldown to `interrupt_cooldown` (if given). At
full charge an `anim` clip named `<anim>_full` plays instead (Link's Great Spin). Charging works with
every cast mode (press, hold, release) and in Action mode (aimed where you point); the player's cursor is
streamed to the host while charging, so the champion turns with it. A press made a moment early (see
`buffer`) keeps its release too, so a tap stays a tap.

#### Ranks (leveling abilities)
Everything starts at rank 0 (not castable). You get one skill point per level up to 18 and spend it
with **Ctrl+Q/W/E/R** or the **+** buttons. Q/W/E go to rank 5 (rank N needs level 2N-1, like
LoL), R to rank 3 at levels 6/11/16. Per ability you can change `max_rank` and `unlock_levels`
(e.g. `[1, 2, 3, 4, 5]`).

Any number can be a **per-rank list**: `"amount": [60, 95, 130, 165, 200]` (rank 1..5), and
expressions can use `rank`: `"amount": "[60, 95, 130][rank - 1] + 0.7 * ap"`.
Abilities that use no lists and no `rank` get stronger automatically instead: +25% damage/heal/shield
per rank (+50% for R) and slightly shorter cooldowns. Set `"auto_rank": false` to turn that off.

#### Empowered abilities
An ability can have an `"empowered": { ... }` version: the same ability with only the listed keys
replaced (e.g. `name`, `description`, `cooldown`, `range`, `effects`, `recast`). Give empower points
with the `empower_point` effect; the player spends one with **Alt+Q/W/E/R** (or the **UP** button)
to switch that ability to its empowered version for the rest of the game. Expressions can check
`empowered('r')`, and the `empower` trigger fires afterwards (`slot`). See `g/`.

#### Variants
An ability can have named `"variants": {"red": { ... }, "black": { ... }}`: each is the same ability with
the listed keys replaced (any keys: `name`, texts, `targeting`, `range`, `cooldown`, `effects`...). A
character kit's `ability_variant` hook picks which one the slot uses right now (`""` = the plain ability);
tooltips, casting and bots all follow it. See `sniff/` (his Red and Black abilities).

**Player-selected variants:** add `"select": {"order": ["bomb", "boomerang", ...], "default": "bomb",
"lockout": [1.0, 0.9, 0.8, 0.7, 0.6]}` next to `variants` and the player picks the variant: hold the
**Ability select** key (default **C**, rebindable in Settings) for a wheel at the cursor and flick toward one
(or turn the mouse wheel / press 1-9 while holding), tap it to swap back to the previously used one, or
click one in the tray above the slot. Selecting is instant and works while crowd-controlled. Every variant
has its own cooldown (its `cooldown`); after any of them, all variants wait `lockout` seconds (a short
shared delay), except variants with `"no_lockout": true`. Cooldown reductions and resets apply to every
variant. The kit's `ability_variant` hook still wins over the selection (Link's Bomb turns into Detonate
while a bomb is out). Link's Adventurer's Pouch is the example (`link/`).

A passive can show a number on its icon with `"display": "counter('stacks')"`.

## Effects

Every effect is `{"type": "...", ...}`. Effects nest: projectiles, areas, zones, traps,
dashes, delays and repeats contain their own effect lists. Any effect may also have:
- `"chance": 0.25` - only happens 25% of the time
- `"if": "t_hp < 0.3 * t_max_hp"` - only happens when the expression is true

### Numbers can be expressions
`"amount": "60 + 0.8 * ap + 0.1 * t_max_hp"`. Variables (`t_` = the current target):

| variable | meaning |
|---|---|
| `ad`, `ap`, `level`, `hp`, `max_hp`, `missing_hp`, `armor`, `mr`, `speed`/`ms`, `size`, `mana`, `max_mana` | your stats |
| `as`, `bonus_as`, `crit`, `ah`, `lethality` | attack speed, bonus attack speed, crit chance, ability haste, lethality |
| `bonus_ad`, `base_ad`, `bonus_hp`, `base_hp`, `bonus_armor`, `bonus_mr` | from items/buffs vs. base (incl. level growth) |
| `ranged`, `melee` | 1 if your basic attack is ranged / melee |
| `t_hp`, `t_max_hp`, `t_missing_hp`, `t_armor`, `t_mr`, `t_mana`, `t_max_mana`, `t_bonus_hp`, `t_ms`, `t_level` | the target's stats |
| `t_champion`, `t_minion`, `t_structure`, `t_ranged` | 1/0 target type |
| `rank` | ability rank (for item/passive triggers: your level) |
| `dist`, `ally`, `i`, `time` | distance to target; 1 if target is an ally; repeat index / trigger count; match time |
| `shield`, `t_shield` | your / the target's current shield amount |
| `in_combat`, `combat_time`, `since_hit`, `since_combat` | champion-combat state (seconds) |
| `moving` | 1 while you are walking |
| `gold`, `kills`, `deaths`, `assists`, `energy`, `legendaries` | your score, Energize stacks (0-100), legendary item count |
| `dmg`, `dtype`, `crit_hit`, `is_attack`, `is_ability`, `is_dot`, `is_aoe` | inside damage triggers: the hit (`dmg` is after armor/MR) |
| `slot` | inside `cast`/`rank_up` triggers: which ability ("q"... compare with `slot == 'r'`) |
| `amount` | inside `heal_ally`/`shield_ally` triggers: how much; inside `cast` triggers: the mana spent |
| `dmg_raw` | inside damage triggers: the hit before armor/MR |
| `cc` | inside `cc_applied` triggers: "stun", "root", "slow", "silence", "knockback" or "pull" |
| `t_self` | 1 if the target is you |
| `at_base` | 1 while you stand in your fountain |
| `t_summon` | 1 if the target is a summon (turrets, wards, pets...) |
| `t_ward` | 1 if the target is a ward |
| `t_monster`, `t_large_monster`, `t_epic` | 1 if the target is a jungle monster / a large one (buffs, Gromp, big camp monsters, Dragon, Baron) / an epic one (Dragon, Baron) |
| `cast_dist` | distance from the caster to the aimed point (`"targeting": "point"`), e.g. a crescent `area` at the aimed distance: `"radius": "cast_dist + 70"`, `"inner_radius": "cast_dist - 70"` |
| `bond`, `t_bond` | your / the target's Bond of Life (in HP, so `bond >= max_hp` means 100%) |

Functions: `has('id')` (you have a status/mark with that id or type), `t_has('id')` (target has it, from
you - or any status of that type like `'stun'`), `t_has_any('id')`, `stacks('id')`, `t_stacks('id')`,
`counter('id')`, `stat('name')`, `t_stat('name')`, `base('name')`, `bonus('name')`, `pre('name')` (a stat
before multipliers, e.g. crit chance before Guinsoo's sets it to 0), `h_stat('name')` (stat of the unit
holding the buff whose trigger runs), `h_hp()`, `h_dist()` (holder's HP / distance to you), `near_allies(r)`, `near_enemies(r)` (champions; `near_enemies(r, 'id')` skips ones carrying your mark 'id'), `near_units(r)`,
`cd('q')` (remaining), `cd_total('r')` (full cooldown of the last cast), `has_item('id')`, `item_count('legendary')`.
`t_facing_away()` is true when the target looks away from you (you are behind it).
Godot math and logic work too (write decimals like `10.0` in `clamp`/`min`/`max` - with whole numbers they return whole numbers): `min`, `max`, `clamp`, `pow`, `sqrt`, `randf()`, `and`, `or`, `not`,
`a if cond else b`, `[10, 20, 30][rank - 1]`. Formulas can use game variables, the helpers above,
and math functions, but cannot access object properties or call arbitrary engine methods.

### On a unit (the current target, or yourself with `"target": "self"`)
| type | keys (defaults) |
|---|---|
| `damage` | `amount` 50, `damage_type` "magic" / "physical" / "true" (or an expression returning one, e.g. `"'physical' if ad > ap else 'magic'"`); `can_crit` (rolls your crit), `attack` (counts as a basic attack: lifesteal, "attacked" triggers), `onhit` (lifesteal applies), `raw` (skips damage modifiers), `vamp` (this hit heals you for at least this fraction, e.g. `"1.0 if t_champion else 0.5"`), `dot` (counts as damage over time for items) |
| `heal` | `amount` 50 (boosted by your `heal_power`); `convert` false = not turned into Bond of Life by `heal_to_bond` |
| `bond_of_life` | adds Bond of Life: `amount` (HP), or `set` it (e.g. 0 to clear); capped at `max` (default 200% of the target's max HP) |
| `shield` | `amount` 100, `duration` 3, `damage_type` "all" / "magic" / "physical" (only blocks that type), `decay` (shrinks to 0 over the duration) |
| `stun`, `root`, `silence` | `duration` 1 (shortened by tenacity). A stun with `"suppress": true` is a suppression: tenacity doesn't shorten it and cleanses don't remove it (Wynn's R) |
| `pin` | `duration` 1 (tenacity): can't move, dash, blink, teleport or be knocked around, but can still attack and cast (Link's Stasis). Crowd control: cleansable, blocked by spell shields |
| `taunt` | `duration` 0.5 (tenacity): the target must attack you, can't move otherwise or cast |
| `disarm` | `duration` 1: no basic attacks (moving and casting still work). Give it an `id` to `remove` it early (G.'s R spin) |
| `guard` | `duration` 1: damage taken (not true damage) loses `flat` before armor/MR, then only `cut` (e.g. 0.33) of the rest gets through; can't attack or cast; slowed by `slow` (0-1) |
| `tether` | links you to the target: `effects` every `interval` (0.1) while it stays within `range`, `on_complete` after `duration` (3) still in range, `on_break` when it leaves first. Both teams see the link. Untargetable doesn't break it |
| `invulnerable`, `stasis`, `untargetable`, `stealth` | `duration` 1. Stasis = invulnerable + untargetable + can't act (Zhonya's) |
| `disarm` | `duration` 1: can't basic attack (not crowd control - e.g. Null's Q wind-up). Give it an `id` to `remove` it early |
| `no_summoners` | `duration` 1: can't use summoner spells (Null can't Flash once his R dash started) |
| `busy` | `duration` 1: can't move, attack or cast (not crowd control - for an ability that plays itself out, e.g. Clorinde's R, or end lag after a dash). `keep_orders` (true): the move or attack order from before is kept and goes on afterwards; `buffer_casts` (true): ability keys pressed meanwhile are remembered (see `buffer`) and cast when it ends |
| `spellshield` | blocks the next enemy ability hit; `duration` (default: until popped) |
| `grievous` | healing reduction: `amount` 0.4, `duration` 3 |
| `slow` | `amount` 0.3 (0-1), `duration` 2, `decay` (fades out over the duration), `additive` (adds on top of the strongest other slow instead of only the strongest counting) |
| `dot` / `hot` | `amount` per second 20, `duration` 3, `interval` 0.5, `damage_type`, `raw`, `vamp` (as on `damage`) |
| `buff` | `duration` 4, `add` {stat: value}, `multiply` {stat: factor}; stacking: `max_stacks` 5 (+`stacks` per application, `refresh` true) - each stack adds the values again; `hidden` (no buff icon/particles); `attack` {...}: replaces basic-attack keys while it lasts (same keys as the character's `attack`, e.g. `{"ranged": true, "damage": "...", "damage_type": "magic", "on_hit": [...]}` - add `attack_range` with `add`) |
| `mark` | invisible stackable marker for bookkeeping: `id` (required), `duration` 5, `stacks` 1, `max_stacks` |
| `remove` | removes your status with `id` from the target (`any_source`: from anyone), or `status`: "slow" (a whole type) |
| `shield_break` | reduces the target's current shields by `amount` (0.5 = half); with `duration`, shields they gain meanwhile are reduced too |
| `cleanse` | removes stun/root/slow/silence/dot/grievous (`cc_only`: only stun/root/slow/silence) |
| `knockback` | `distance` 220, `duration` 0.25, `from` "origin" (center of the blast / projectile), "self" or "aim" (along the ability's aim, e.g. a projectile's flight direction: Wynn's Q carries enemies with it), `over_walls` (carried over terrain, lands on the nearest open ground), `on_wall` [effects on the unit if it slams into terrain or a `wall` on the way - Nad's Q; towers don't count] |
| `pull` | toward you; `distance` (default: all the way), `duration` 0.25, `on_wall` (as on `knockback`) |
| `swap` | you and the target swap places |
| `mana` | restore `amount` mana (negative drains) |
| `reveal` | the target is visible to your team through fog of war (and stealth) for `duration` 2 |
| `sight` | your team sees a circle of `radius` (1350) around `at` ("pos") for `duration` 2, as if you stood there; nothing is shown to the enemy (Wynn's E) |
| `level_up` | the target champion gains a level |
| `xp` | the target champion gains `amount` experience |

Repeated statuses from the same ability refresh instead of stacking. Add `"stack": true` to let
them stack, or `"id": "burn"` to share one status between abilities; `"keep_longer": true` keeps the
longer of the old and new duration when refreshing, and `"persist": true` keeps a status through death. (Marks add a stack each time they are applied.) Enemy spell shields block
ability effects (not basic attacks or item effects).

More effect keys: `damage` takes `force_crit` (an expression; while true the hit always crits for your crit
damage, e.g. `"t_facing_away()"`) and `hitstop` (seconds: a landed hit freezes the attacker's and the victim's
poses for a moment and kicks the camera - purely visual, the game keeps running) and `"hit_dir": "aim"` (the hit
effect, its sparks and the victim's flinch go the way the cast was aimed instead of away from where the hit came
from: for a dash that cuts through its victims, so the effect lies along the dash). `dot` takes `live` (true:
`amount` is worked out again on every tick, so it can use the target's health right then; `damage_type` can be
an expression). A `dash` with `phase_terrain` (true) crosses walls; if it ends inside a wall you land on the
nearest open ground. `dash` and `knockback` take `arc` (a height: the body visibly jumps along a curve while
its shadow stays on the ground). `projectile` takes `"reflectable": false` (a parry - Link's shield - can block
it but never sends it back) and `"parry": false` (the same, for kits that check it).

**Bond of Life** (from Genshin Impact) is healing debt, shown as a crimson strip on the health bar
(outlined once it reaches 100% of max HP). Healing - after `heal_power`, `heal_received` and grievous
wounds - pays it off first and only the rest restores HP, so heal bonuses matter a lot to champions
that heal themselves for more than their Bond. It lasts until paid off (or death). Paying it off
completely fires the `bond_cleared` trigger.

### You / your champion
| type | keys |
|---|---|
| `gold` | `amount` - gives you gold (floating text for you) |
| `counter` | permanent number on your champion (stacks like Mejai's): `id`, `add`, `set`, `mult`, `max`, `min`. Read with `counter('id')` |
| `empower_point` | gives you `amount` (1) empower points to spend on an ability's `empowered` version |
| `cooldown` | `slot` "q"/"w"/"e"/"r"/"basic" (q+w+e)/"all", `amount` seconds (or fraction of the remaining time with `"percent": true`; negative lengthens them), or `"reset": true`. With `"target": "target"` it changes that champion's cooldowns instead of yours (an ally you buff, or an enemy - spell shields block it), e.g. Nad's R |
| `item_cooldown` | `item` id or "all", `amount` / `reset`; or `set`: put this item's active on that cooldown |
| `passive_cooldown` | puts the running trigger (or this item's passive number `passive`) on cooldown `amount` - the item slot shows it |
| `attack_reset` | your next basic attack is ready immediately |
| `modify_damage` | only inside `deal_damage_pre` / `take_damage_pre` triggers: `mult`, `add` change the hit (after armor/MR) |
| `fire_event` | runs your triggers for `event` (default "attack") again on the current target, except the trigger doing it - e.g. "apply on-hit effects twice" |
| `transform` | only in item passives: replace this item with `into` (e.g. Manamune -> Muramana) |

### Movement (you)
| type | keys |
|---|---|
| `dash` | `to` "aim" (toward the target point) / "direction" (full distance) / "back" / "target" / "behind_target" (continue `distance` units past the target's center); `distance` 350, `min_distance` (aim dashes go at least this far), `speed` 1400, `on_hit` [effects on each unit passed through], `stop_on_hit`, `on_end` [effects at the landing spot], `phase_terrain` (default true: dashes fly over walls and land on the nearest open ground; false stops at walls), `buffer_casts` (true: ability keys pressed during the dash are remembered, see `buffer`, and cast when it is over) |
| `teleport` | `to` "pos" (default) / "target" (behind the target) / "around_target" (a random spot `min_distance` 120 - `distance` 220 from the target's edge, on a different side than now, facing it) / "home"; `show` false hides the blink effect |

### Spawners
| type | keys |
|---|---|
| `projectile` | `speed` 900, `range` (ability range), `radius` 12, `color`, `sprite` (an image in your folder, drawn instead of the orb; `sprite_size` its size in units, `spin` degrees per second it turns, e.g. G.'s thrown axe), `count` 1, `spread` (degrees, 360 = ring), `pierce` false/true/number, `stop_on_champion` (pierce, but stop at the first champion), `hit_radius` (collision radius if wider than the visual `radius`), `homing`, `returns` (boomerang; with `"return_hits": false` the way back hits nothing and `on_end` runs where it turns), `through_walls` (default true: projectiles fly over terrain; false stops them at walls), `affects` "enemies"/"allies"/"all", `hits_structures`, `offset` (it starts this far ahead along the aim: released in front of you, not inside you), `from_socket` (e.g. "muzzle": it leaves from that socket of your sprite in the cast's hit frame, see Sprites), `plain` (true: only its `sprite` or orb - no glow, trail or sparkles behind it), `look` (a character kit draws it, see Kits: projectile looks), `on_hit` [...], `on_end` [... when it stops] |
| `area` | instant explosion. `at` "pos" (default) / "self" / "target", `radius` 150, `delay` (shows a warning circle first), `scatter` (random offset), `angle` (cone toward the aim, e.g. 70), `affects`, `hits_structures`, `color`, `show` (false = no blast visual, for auras), `filter` "champions"/"minions"/"summons"/"non_champions", `offset` (move the center forward along your aim), `exclude_target`, `exclude_self`, `sort` "nearest"/"farthest"/"lowest_hp"/"lowest_hp_percent"/"champions_first"/"champions_lowest_hp"/"random", `max_targets`, `wards` (also hit wards - normally abilities ignore them), `inner_radius` (only units at least this far from the center: the outer ring; on a cone the aiming indicator marks it), `outer_cut` (only units closer than this), `effects` [... per unit inside]. `"shape": "cross"`: instead of a circle, `arms` (4) arms from the center turned `rotation` degrees from the aim (45 = an X), each `arm_length` (300) long and `arm_width` (120) wide at the center, thinning to a point (`"taper": false` keeps them straight); a unit counts when its hitbox touches an arm or the center (Lilly's Q). `"affects": "all"` also hits allies (friendly fire): the attacker gets no healing, kill credit or item procs from it, and an ally it kills counts as an execution |
| `beam` | instant line from you. `length` (ability range), `width` 70, `delay`, `affects`, `effects` [...] |
| `zone` | lingering circle. `radius` 160, `duration` 4, `interval` 0.5, `tick_delay` (default 0), `follow` (true = aura around you), `affects`, `effects` [... per unit each tick], `on_tick` [... once per tick at the center], `on_expire` [...]. An `id` replaces any active zone with the same ID from this caster. `sprite` with `sprite_size` shows a floating marker over the circle. |
| `refresh_zone` | resets the remaining duration of this caster's active zone with the given `id`, without moving it or changing its pulse timing. Optional `effects` run once at the zone's position if refreshed. |
| `trap` | `radius` 60, `duration` 30, `arm_time` 0.6, `hidden` true, `effects` [... on the unit that steps on it] |
| `summon` | `name`, `count` 1, `duration` 10, `stats` {max_hp, attack_damage, attack_range, attack_speed, move_speed, armor, vision...}, `ranged`, `stationary` (turret), `size` 0.7, `sprite`, `on_hit` [...], `on_death` [...], `ward` (a ward: 1 damage per basic attack, ignored by minions and towers), `reveal` (sees stealthed enemies in its vision), `limit` (max of these per owner; the oldest disappears) |

Abilities don't hurt towers, inhibitors or the Nexus unless you set `"hits_structures": true` (basic
attacks and their on-hit effects - "empowered attacks" - always do). Basic attacks hit structures for
AD + 60% AP, as magic damage when 60% AP is more than your bonus AD, and never crit them.

### Visual effects (optional)
Every hit plays an impact animation automatically (melee champions slash in a color matching the
character, ranged attacks spark, abilities burst in the effect's `color`). You can pick specific ones:
- on `damage`: `"vfx": "fire"` - the impact played on each unit hit
- on `area`: `"vfx": "fire"` - the explosion style
- in `attack`: `"hit_vfx": "fire"` - your basic-attack impacts

Names: `spark`, `star`, `twinkle`, `splat`, `burst`, `claw`, `streaks` (these are tinted with the
effect's `color`), `fire`, `poison`, `star_red`, `claw_red`, `streaks_red`, `magic`, `smoke`,
`slash` (palette picked from the color) or a specific slash like `slash2_c4` (styles 1-3, palettes c1
lime, c2 red, c3 violet, c4 orange, c5 cyan), and `none`. They come from `assets/vfx/`.

### Flow & fun
| type | keys |
|---|---|
| `delay` | `time` 1, `effects` [...] |
| `repeat` | `count` 3, `interval` 0.25, `effects` [...] |
| `random` | `options`: [effect or [effects], ...] - one is picked |
| `text` | floating text: `text`, `color`, `size` 28, `at` "target" |
| `vfx` | a visual only: `kind` "ring" (`at`, `radius`) / "blast" (`at`, `radius`, `vfx`) / "line" or "beam" (`from`, `to`, `width`) / "line_warn" (a line both teams and bots see for `dur` seconds, from `from` (the caster) along the aim, `length` (ability range) long and `width` wide; for a line that goes off after a cast time, Lilly's E) / "telegraph" (a warning both teams see for `dur` seconds: circle, or a cone with `angle` toward the aim and its edge beyond `inner` marked; `"follow": true` keeps it on the caster while he moves; good in `start_effects`) / "particles" (`at`, `radius`, `style`: "sparks", "embers", "debris" or several joined with "+"). Any `vfx` / `hit_vfx` style can also get those bursts on top, e.g. `"slash2_c2+sparks+embers"` |
| `sound` | `file` (.wav/.ogg in your folder), `volume` (dB), `at` "self", `pitch` 1 (playback speed), `pitch_var` (random +- share, so repeated sounds vary) |
| `animation` | replays one of the caster's sprite animations: `action` "attack" / "cast" / "cast_q" ... "cast_r" / "cast_r_recast", `windup` 0; or `clip`: any clip by name (e.g. "parry"), with `hold` true so walking doesn't cut it off before its committed part |
| `camera` | points the caster's camera at the target (`focus` "target", or "self") for `duration` 1 second |

### Pithing Needle (nothing to do for you)
The Pithing Needle item (and Anathema's Chains) lets a player pick an enemy whose formulas can't scale with
that player's stats. **You don't need to do anything for it**: every number and condition the engine
works out through `Effects.num` / `Effects.damage_type` (all effect fields, `if`, `chance`, `force_crit`,
live dots, kit code that calls `Effects.num`...) is checked automatically. When the caster is the
picked enemy and the target (or a mark's holder) is the Needle owner, everything the formula reads about
them is tried at 0 and at 9999 and the best value for the owner is used:
- target variables `t_...` (also new ones you add to `VARS`) except health and "what kind of unit" ones
  (`t_hp`, `t_max_hp`, `t_missing_hp`, `t_bonus_hp`, `t_shield`, `t_champion`, `t_ranged`...),
- stats named in calls like `t_stat('lethality')` / `h_stat('tenacity')` (not `max_hp`),
- any other `t_`/`h_` function (except `t_has`, `t_has_any`, `t_stacks`, `t_facing_away`, `h_hp`,
  `h_dist`): then all of the owner's stats are pinned at once.
A damage type chosen from their stats becomes the type they resist best. The only thing it can't see is
GDScript kit code that reads a target's `stats` directly to compute damage - work such formulas out
with `Effects.num` instead (which is the normal way anyway).

## Passive triggers
```jsonc
"triggers": [
  { "on": "attack", "every": 3, "effects": [ ... ] },        // every 3rd basic attack hit
  { "on": "interval", "interval": 5, "effects": [ ... ] },
  { "on": "lethal", "cooldown": 90, "effects": [ {"type": "heal", "amount": 300} ] }
]
```
Triggers accept `every`, `chance`, `cooldown` (number/expression/per-level list) and `if`.
Inside a trigger, `rank` is your level, so `[..18 values..]` lists scale with level.

| event | when / the target |
|---|---|
| `attack` | your basic attack hit something (target = victim; `crit_hit`) |
| `attack_launch` | you started a basic attack (before it lands) |
| `energized` | an attack hit when Energize was full (100 stacks from moving/attacking; it resets) |
| `cast` | you cast an ability (`slot`) |
| `deal_damage_pre` | you are about to damage something (`dmg`, use `modify_damage`) |
| `deal_damage` | you damaged something (`dmg`, `dtype`, `is_attack`, `is_ability`, `is_dot`, `is_aoe`, `crit_hit`). Damage from triggers/items doesn't fire it again unless the trigger has `"procs": true` |
| `take_damage_pre` | you are about to take damage (target = attacker, `modify_damage`) |
| `take_damage` / `damaged` | you took damage (target = attacker) |
| `attacked` | an enemy basic attack hit you (target = attacker) |
| `low_health` | you got hit below `threshold` (0.3) of max HP |
| `lethal` | you would die: effects run and you survive with at least 1 HP - give it a cooldown! |
| `kill`, `champion_kill` | you got the kill (target = victim) |
| `takedown` | you killed or assisted on a champion (`amount` 1 = kill, 0 = assist) |
| `death` | you died |
| `heal_ally`, `shield_ally` | you healed/shielded another champion (target = ally, `amount`) |
| `cc_applied` | you stunned/rooted/slowed/silenced/knocked back an enemy champion (`cc`) |
| `cc_received` | an enemy champion's effect stunned/rooted/slowed/silenced/knocked you back (target = them, `cc`) |
| `buff_ally` | you gave a `buff` to another allied champion (target = ally) |
| `spellshield_pop` | your spell shield blocked something |
| `blocked` | your `invulnerable`/`stasis` stopped an enemy's damage or crowd control (target = them; `dmg`... or `cc`) - parries |
| `bond_cleared` | your Bond of Life was fully paid off |
| `interval` | every `interval` seconds |
| `dash` | you dashed, blinked or teleported (target = you, `pos` = destination) |
| `summoner` | you used a summoner spell (`slot` = its id, e.g. `slot == 'flash'`) |
| `spawn`, `level_up`, `rank_up`, `buy`, `item_used` | as named |

**Triggers on statuses**: a `buff` or `mark` can carry `"triggers": [...]` that work while it lasts
(any event except `interval`). They run as whoever applied the status, aimed at the event's target;
`"target": "holder"` (and `"at": "holder"`) means the unit carrying the status. Extra keys:
`"consume": true` (status ends after firing), `"charges": 3`, or `"while_dead": true` (it also fires while whoever
gave the status is dead; normally a dead giver's triggers sleep - Lilly's R revive). Example - an ability
that makes your next 3 attacks burn:
```jsonc
{"type": "buff", "target": "self", "id": "hot_hands", "duration": 6, "triggers": [
  {"on": "attack", "charges": 3, "effects": [{"type": "dot", "amount": 20, "duration": 2}]}
]}
```

## Character kits (engine code for one character)
Some characters need rules the effect system can't express (Ava's pet bat, her scarabs, the
team vote). That code lives in a **kit**: a script with static functions, e.g.
`scripts/combat/ava_kit.gd`. The engine never calls a kit by name; it only asks the registry in
`scripts/combat/kits.gd`, and `Kits._kits()` is the one line that lists the kits. A kit has:
- `static func register()`: adds what it brings with `Kits.add_effect("type", func(e, ctx): ...)`
  (new effect types usable in any character.json), `Kits.add_entity("kind", Script)`
  (`world.spawn` kinds), `Kits.add_fx("kind", func(w, d): ...)` (events sent with `world.fx`, played
  on every machine) and `Kits.add_command("name", func(ch, args): ...)` (player commands).
- `static func install(ch)`: called once per champion; puts callbacks into `ch.hooks` only when the
  character's `"rules"` block has the keys it handles. Hooks the engine calls: `tick`(ch, delta), `command`(ch, cmd, args) -> bool, `kill`(ch, victim),
  `draw`(ch, node) (over the health bar), `item_stats`(ch, stats, mult, {armor, magic_resist} from
  items), `ally_damage`(ch, victim, dealt) (friendly fire), `ally_kill`(ch, victim), `guard_hit`(unit,
  source, hit) (a hit landed during a `guard`). Champions without hooks pay nothing.
- `static func scoreboard_rows(ch) -> Array`: rows under a champion on the scoreboard (Tab):
  `{"text", "color", "check": bool, "cmd", "args"}`; a row with `check` gets a checkbox that sends
  `cmd` with `args + [not check]`.

Generic engine fields a kit (or a summon script) can set:
- `champion.disabled_slots[slot] = true`: the slot can't be cast; the HUD draws a red X on it.
- `unit.aggro_priority`: added to towers' and minions' target score (negative = hit first, like
  Yorick's ghouls).
- `unit.area_damage_taken`: multiplier on damage from area effects (Ava's scarabs take 0.5).
- `summon.follow_recall = true`: when the owner's recall finishes, the summon is teleported to the
  fountain too and `on_owner_recalled()` runs.
- stat `move_speed_uncapped`: move speed added after the soft cap above 415 (slows still apply).
- stat `move_speed_override`: when positive, replaces the usual move speed calculation; slows still apply.

Ava's `"rules"` keys (read by AvaKit; another character can reuse any of them):
`team_vote` {slots, hp_fraction, window}, `heavy_armor` {item_resist_bonus, ms_loss_per_100,
ms_loss_max}, `low_hp` {enter, exit}, `greatshield` {weapon_time, weapon_item_resist,
speed_per_point, speed_per_point_parry, parry_cooldown_cut, stun_range, weapon_effects},
`jurgen` {...} and `scarab` {...} (see `characters/ava/character.json`). Effect types it adds:
`jurgen` (summon / order the bat), `greatshield` (W block with parry), `scarabs` (`count`, `max`).

G.'s `"rules"` keys (read by GKit, `scripts/combat/g_kit.gd`; any character can reuse them):
- `kill_stacks` {counter, normal 1, large 3}: the counter grows when you kill an enemy unit (not wards);
  champions, towers, cannon/super minions and large/epic monsters give `large`.
- `stack_stats` {counter, per_stack {stat: value}}: flat stats per point of the counter (added like item stats,
  so they count as bonus stats, e.g. `bonus_hp`).
- `empower` {counter, thresholds [50, 100, 150, 200], slots, prefix "emp_", label "UP", color, bot_order}:
  every threshold reached gives one choice. Choosing sets the counter `emp_q` (prefix + slot) to 1, so the
  character's JSON switches values with expressions like `"cooldown": "[13, 11][rank - 1] if counter('emp_q') > 0 else [14, 12][rank - 1]"`.
  The HUD shows the label above each slot that can be chosen; clicking it or Ctrl/Alt + the ability key
  (while a choice is open, instead of levelling up) chooses it. Bots choose in `bot_order`.
- `cooldown_reset_mark` {slot: mark id}: while you carry your own mark with that id, the slot's cooldown
  resets as soon as its recast is over (G.'s R: a takedown during the spin).
- `badges` {slot: expression}: a number drawn in the slot's corner (`"p"` = passive), e.g. stacks.
- `role` "mage" / "marksman" / "bruiser" (engine, any character): what bots and the shop's recommended
  build treat you as. Without it, any champion with mana counts as a mage.
- `stat_conversions` [{"from", "to", "ratio"}] (engine, any character): part of one stat is added to another,
  after items and buffs, e.g. Null's `{"from": "lethality", "to": "attack_damage", "ratio": 0.5}`. The added
  amount counts as a bonus stat (`bonus_ad`).
- `gold_gain` (engine, any character): extra share of all gold income - passive gold, kills, assists, minions,
  monsters, turrets, objectives and `gold` effects, not selling or starting gold. Nad's `0.33` = +33%.
- `item_stats` (engine, any character): items give this share of their stats, mythic bonuses included; stat
  multipliers keep that share of their bonus (Nad's `0.9`: Rabadon's +40% AP becomes +36%).
- A `dash` with `"stop_on": "champions"` (and `stop_on_hit`) only stops at champions; minions and monsters it
  passes through still get its `on_hit` (Null's R checks `t_champion` there).

Effect types GKit adds: `knockup` (`duration` 0.5: airborne in place, can't move/attack/cast) and
`unstoppable` (`duration`: enemy stuns, roots, silences, taunts, knockbacks and pulls don't land; slows still do;
give it an `id` to `remove` it early). A `dash` can take `hit_radius` (default: your radius + 10) for its `on_hit`.

Effect type NadKit adds (`scripts/combat/nad_kit.gd`, any character can use it): `wall` raises a temporary wall
(`scripts/combat/spectral_wall.gd`) centered on `at` ("pos" default, "target", "self") and turned to face you:
`length` 500, `thickness` 50, `duration` 4, `color`. Nobody walks through it - units collide with it like terrain,
paths lead around it, and knockbacks slam into it (their `on_wall` effects go off) - but projectiles, basic
attacks, abilities and vision pass through. Units standing where it rises are moved out to the side they were
on; dashes fly over it like over terrain. Bots raise it right behind the enemy champion they fight.

Sniff's `"rules"` block is `"sniff"` (read by SniffKit, `scripts/combat/sniff_kit.gd`): stacks (`max_stacks`,
`level_every`, `level_max_stacks`), `first_item_bonus`, `colors`, `out_of_combat`, `wall_grace`, `first_hit`,
`extra_slow`, `black_debt`, `red_gold`, `red_bonus`, `black_bonus`, `charge`, `r_mark`, `umbris`, `bot_colors`
(see `characters/sniff/character.json`; the numbers there are the ones the kit uses). Effect types it adds:
`sniff_charge` (start Red charge stacks), `sniff_discharge` (Red W), `sniff_bane` (Black W), `sniff_pmv`
(Red E), `sniff_umbris` (Black E with charges), `sniff_assassinate` (Black R). Command: `sniff_pick` ["red"/"black"]. It also adds the generic effect `settle`
(put it in a terrain-crossing dash's `on_end`: if the caster ended inside a wall, it moves to the nearest open ground).
Its counters (`sniff_stacks`, `sniff_picks`, `sniff_c1`..`sniff_c9` = 1 Red / 2 Black, `sniff_color`,
`sniff_charge`, `sniff_echarges`, `sniff_ooc`) can be read in expressions and set with the itemtest `counter:` step.

More hooks any kit can install (all optional, champions without them pay nothing):
- `dealt`(ch, victim, dealt, dtype, hit): every hit the champion lands, after armor/MR (not on friendly fire).
  `hit` has `attack`, `ability` (slot), `item`, `dot`, `aoe`, `proc`, and `cast`: a number shared by every hit of one
  ability cast (`ctx.cast_id`), so a kit can tell "the first enemy this cast hit" apart from later ones.
- `unit_died`(ch, unit, killer): every death in the match, before the victim's marks and damagers are cleared.
- `ability_variant`(ch, slot) -> String: which `variants` entry the slot uses.
- `ability_cost`(ch, ability, cost) -> float: changes mana costs (Sniff's Black 5: +10).
- `heal_mult`(caster, ctx) -> float: multiplies `heal` / `hot` effects the champion gives (ctx has `item`, `src_slot`).
- `attack_override`(ch, target) -> Dictionary: attack keys for this one attack, e.g. `{"ranged": false,
  "damage_mult": 1.2, "hit_vfx": "slash"}` (Sniff's dagger in melee range). `damage_mult` works in any `attack`.
  `"finisher_anim": true` plays the sprite's `attack_finisher` clip for that attack (Sniff's dagger stab).
- `attack_start`(unit, target) -> bool: after normal target/range/can-attack checks, return true to
  own the attack's startup instead of starting the ordinary interruptible windup.
- `attack_replace`(ch, target) -> bool: return true to replace a champion's attack before its crit roll,
  basic attack triggers, runes, and delivery, while retaining attack-order bookkeeping (Yareli's Overdrive).
- `attack_delivery`(unit, target, damage, crit, attack, pierce) -> bool: after damage/crit and
  attack-launch callbacks, return true to own delivery. Snapshot the payload and eventually use
  `land_attack` to retain normal damage, item/rune on-hits and hit callbacks. The kit owns movement,
  impact targetability checks, cancellation and recovery (Shadowsniper's committed sword strikes).
- `hud`(ch, control): draw live kit feedback above the stats/ability panel without rebuilding choice buttons.
- `tip_extra`(ch, slot, expanded) -> String: extra live lines under a tooltip (`"p"` = passive).
- `bar_mark`(local_champion, unit) -> float: an HP value marked on other units' health bars, drawn only for that
  player (Sniff's Assassinate kill line; 0 = none). The itemtest step `bar_mark` prints it for the enemy.
- `champion.choice_buttons = [{"text", "color", "cmd", "args", "enabled", "tip"}]`: buttons above the ability bar that
  send `cmd` (a row without `cmd` is a label). Sniff uses it for his Red / Black choice.
- Scoreboard rows (`scoreboard_rows`) can be `{"parts": [{"text", "color"}, ...]}` to draw one row in several colors.
- `cast_slot`(ch, slot, aim, target_id) -> int: runs before every cast. 1 = the kit handled it (cast), 0 = refused,
  -1 = normal cast. With `"press_cast"` and the `slot_release` command it lets a kit run a slot as press / hold /
  release (Lilly's W).
- A hit can name the unit that physically landed it with `"by": unit` while a champion gets the credit (Lilly's
  zombies deal damage as her): towers then aggro on that unit, not on the champion.
- fx data keys: `"only_team": T` (only that team sees it, e.g. a stealthed champion's blink) and `"always": true`
  (everyone sees it, even in fog of war).
- `incoming_damage`(unit, src, amount, dtype, hit) -> float: changes or negates a hit on the champion before
  anything else (Link's shield). `hit` has `attack`, `ability` (slot), `dot`, `dir` and `from` (where an ability
  hit came from: the blast center, the projectile...).
- `absorb_damage`(unit, src, amount, dtype, hit) -> float: called after armor / magic resist and every other
  modifier, just before shields; returns how much of the hit still reaches the champion (the rest was taken
  elsewhere: half of what Yareli takes goes to Merulina). The attacker still dealt all of it (lifesteal, triggers);
  the number over the champion shows only the part it took.
- `move_clip`(unit) -> String: while the unit walks, the sprite clip to show instead of `run` / `walk` (any clip
  of the sprite; unknown names fall back). Runs on every screen (Yareli's board banks, brakes and drifts).
- `incoming_status`(unit, status, src) -> bool: return false to refuse enemy crowd control (stun, root, slow,
  silence, taunt, pin, and knockbacks/pulls as `{"type": "knockback", "vec", "time"}`). Statuses carry
  `src_slot` ("r" for ultimates).
- `intercept`(unit, projectile) -> bool: a projectile is about to hit the champion; return true to take it over
  (`projectile.reflect(by, direction)` sends it back for `by`: it joins that team, keeps its thrower's numbers
  through `stats_from`, and `by` gets the credit; basic attacks fly back at their attacker as plain damage),
  or destroy it. `projectile.thrower()` is who sent it; `projectile.reflectable` is false for `"reflectable":
  false` ones; kit-scripted ones (`swept_hit`) can only be blocked.
- `charge_rate`(ch, slot) -> float (1 = normal charging speed), `charge_start`(ch, slot, ctx),
  `charge_cancel`(ch, slot): charged abilities.
- `cast_clip`(ch, ability, clip) -> String: swaps the clip a cast plays (Link's Light Arrow released in mid-air
  plays `bow_fire_air`). `trail_color`(unit, clip) -> Color: the color of a blade trail (see Sprites).
- `show_windup`(unit) -> bool: false keeps the wind-up ring away right now (Clorinde's rapid pistol shots).
- Projectile looks: `Kits.add_look(name, Callable(projectile, node, lit))` draws projectiles with `"look": name`
  (an ability's `projectile`) or `"projectile_look": name` (an attack) on two nodes turned along the flight (+x ahead):
  `lit` false is drawn normally, then `lit` true additively. `projectile.origin` is where it was released,
  `projectile.look_data` what it was spawned with (an attack's shot also has `crit` and `pierce`).
- `selected`(ch, slot, variant): the player picked a variant of a `select` ability.
- `unit.damage_watchers[key] = Callable(unit, src, dealt, dtype, hit)`: told about every hit a unit takes,
  whoever deals it (Link's Stasis stores them as momentum). Remove the key when done.
- Visual-only tools: `unit.play_clip("name", windup, hold)` plays any sprite clip; fx events `hitstop` {"v": [net
  ids], "d": seconds, "p": where (camera shake), "s": the striker's net id (if its action is a moment short of its
  hit frame it jumps there, so the freeze holds the impact pose), optional "a": angle + "pu": px (a directional camera
  punch instead of the shake)}, `arc` {"v", "d", "h", "from_current"} (a jump arc), `lift` {"v", "h"} (rest
  at a height, e.g. standing on something; `"hold": true` keeps the current height), `screen_flash` {"v", "color",
  "d"} (only that champion's player sees it), `lunge` {"v", "x", "y", "at", "r", "h", "b", "q"} (the sprite leans by
  (x, y) px, fully there `at` s after action `q` (its `anim_seq`) starts on that peer, easing in over the last `r`
  s, holding `h` s, easing back over `b` s) and `warp` {"v", "to", "dur"} (bullet time: the body's jump-arc clock
  eases to `to` (1 = normal) over `dur` s; a kit slowing the real movement by the same `unit.time_warp` keeps
  everything in step - Link's Aerial Focus; for the local player it also brings a vignette, a slight zoom-in and
  muffled sound).
- Champion fields: `track_aim` (the player's cursor is streamed to `aim_point` and the champion faces it, e.g.
  Link's raised shield), `aim_facing` (walking doesn't turn the champion).

Link's `"rules"` block is `"link"` (read by LinkKit, `scripts/combat/link_kit.gd`): `beam` {threshold, amount,
range, speed, ring_radius, ring_full_bonus, ring_mult}, `shield` {melee_range, stagger, stagger_push, counter,
counter_bonus}, `bomb` {jump, jump_cost, shield_jump, vault, bat}, `plunge` {radius, mult, slow, slow_time},
`vantage` {vision, reveal, leap, charge_rate}, `aerial` {charge_rate, ease_in, hold, linger, ease_out, min_speed,
leap_time, float} (Aerial Focus: the leap slows to `min_speed` over `ease_in` s, can be held `hold` s, and speeds
back up over `ease_out` s starting `linger` s after the shot; a leap with less than `leap_time` s left is stretched,
same landing spot; `float`: px the body still rises meanwhile), `arrow` {prism_mult, prism_angle}
and `sounds` {cue: "sfx/file.ogg"} (cue names in `characters/link/sfx/README.md`; missing ones use built-in
stand-in sounds). The ability numbers are on the effects themselves: `link_step`, `link_strike`, `link_spin`,
`link_shield`, `link_bash`, `link_bomb`, `link_detonate`, `link_boomerang`, `link_hookshot`, `link_cryonis`,
`link_stasis`, `link_fairy`, `link_arrow` (see `characters/link/character.json`). Entities: `link_bomb`,
`link_boomerang`, `link_hookshot`, `link_pillar` (an ice pillar: a ward-like summon that stands like terrain),
`link_shot` (beams, the Light Arrow, ice shards). Props come from `characters/link/props/props.json`
(`LinkVisuals.draw_prop`), with drawn stand-ins when they are missing.

**New champion checklist:** set `"rules": {"class": "mage"}` (or `marksman`, `assassin`, `bruiser`,
`tank`, `support`) for item recommendations and bots; review the suggested items in the shop.
Bundled champions may instead be categorized in `BotKit.CLASSES`. An optional curated `build` or
`rules.builds` gives the advisor a more specific core; otherwise it uses the class and stats.

Roster rules (engine, any character): `"builds": {"AD Skirmisher": [item ids], "AP Hero of Magic": [...]}` are
curated builds: the shop's recommended build uses the first and offers a choice between them (unknown items
are skipped); `"bot_pick": false` keeps random bots (and ARAM bot cards) from ever getting the character.

Generic engine fields used by these (any kit can set them): `champion.slot_offers[slot] = "UP"` (button above
the slot, sends the `slot_offer` command), `champion.slot_marks[slot] = Color` (glowing border),
`champion.slot_badges[slot] = "12"`. Hooks: `command`(ch, cmd, args) -> bool (return true to take a command
over before the engine), `kill`(ch, victim). The kit sends offers, marks, badges and counters to clients
with the `kit_slots` fx event.

XxTheRealShadowSniperKing2(FirstWasTaken)xX's `"rules"` keys (read by ShadowKit, `scripts/combat/shadow_kit.gd`;
any character can reuse them):
- `takedown_upgrades` {counter, unlocks {slot: takedowns}, color}: the passive icon shows "takedowns/next"
  (badge `p`), unlocked slots glow, and a text pops up at each threshold. The counter grows in the JSON
  (`"on": "takedown"` trigger with a `counter` effect), and the abilities check it with `counter('...')`.
- `rank_stats` {slot: {stat: [per rank]}} and `rank_stats_mult` {slot: {stat: [factor per rank]}}: stats an
  ability gives while learned (Q's lethality, W's ability haste, R's % AD). They count as bonus stats.
- `out_of_combat_stats` {slot: {stat: [per rank]}}: the same, only while out of champion combat (E's speed).
- `hunt` {slot, mark, range, threshold, speed, angle, permanent, color}: enemy champions carrying your status
  `mark` (a `buff` + `reveal` with that id) lose it when they heal above `threshold` (fraction of max HP, per
  rank). While `permanent` (an expression) is true, every enemy champion within `range` below the threshold
  carries it. Moving toward a marked champion (within `angle` degrees) gives `speed` move speed.
- `kill_reset` {slot, if}: a champion kill resets the slot's cooldown while `if` is true (after an open recast ends).
- `name_tag` {color, size}: the champion's name is drawn above its head for everyone, in full.
- `visuals` {finisher_status, bleed, true_bleed_at}: turns on his drawn effects (`scripts/vfx/shadow_fx.gd`).
  While he carries `finisher_status`, his basic attack plays the `attack_finisher` clip (R's leap). The host
  tells every client who carries his `bleed` status and who he hunts, and the overlay draws the dripping blood
  (heavier at low health, a red skull near death, black with crimson lightning from `true_bleed_at`
  takedowns), the red wolf eye over hunted champions, claw marks toward them (his screen only), the hunted
  player's red screen edge, his eye trail, falling feathers, the wolf shadow (9 takedowns) and the burning
  tanto (15). Enemy champions he kills fall apart into feathers.
- The `ssk_vfx` effect plays one of those drawn effects: `{"type": "ssk_vfx", "fx": "q", "at": "self"}`.
  `fx` is `feathers` (`n`), `q` (`len`), `q_hit` (`x`: the X slash and the death symbol), `w_ch`, `w_cres`
  (`r0`, `r1`, `ang`: the crescent band), `w_circ` (`r`, `up`), `w_slam` (`r`), `chains` / `thorns` (`dur`, on
  `at: "target"`), `glass`, `howl` (plays `sounds/howl.wav` across the whole map), `heart`, `r_hit`, `wings`
  (`span`), `wave` (`w`, `len`). Numbers may be expressions. `at` is `self`, `target` or `pos`; `"always": true`
  shows it through fog of war. The art in `fx/` (`wolf_howl.webp`, `wolf_run.webp`, `death.png`) and the
  sounds in `sounds/` are rendered or synthesized by `tools/shadow_sprites/` (wolf_blender.py, pack.py).

Null's visuals (NullKit, `scripts/combat/null_kit.gd`; drawn by `scripts/vfx/null_fx.gd`):
- `"rules": {"visuals": {"select": "null_e", "select_hits": "null_e_hits", "buff": "null_w"}}`: the host tells
  every client which enemy carries the `select` mark (with `select_hits` stacks) and whether the `buff` is up. The
  overlay draws a marching-ants selection box with "SELECT n/4" on that enemy, cyan brackets around him during the
  buff, random glitch bursts of his own sprite (sliced, red/cyan split, pixel blocks, scanlines, error words) and
  floating binary digits. Enemy champions he kills dissolve with a "404" error window.
- The `null_vfx` effect: `{"type": "null_vfx", "fx": "q_burst", "at": "pos", "r": 175}`. `fx` is `q_charge` (a
  "LOADING" bar, `dur`), `q_burst` (`r`), `w_blink` (from the cast origin to where he is now), `e_select`, `e_pop`,
  `r_trail` (a datamosh trail of his sprite, `dur`), `r_kick` (`r`, `ang`) or `deleted`. Sounds come from
  `sounds/` in his folder; `fx/tab.png` is Q's projectile `sprite`. The sprites are rendered by
  `tools/null_sprites/` (null_blender.py, pack.py).

Clorinde's kit (`ClorindeKit`, `scripts/combat/clorinde_kit.gd`; drawn effects `scripts/vfx/clorinde_fx.gd`). Her
abilities are plain JSON effects; the kit only adds looks, and any character can use it:
- The `clorinde_vfx` effect plays one of her drawn effects on every client: `{"type": "clorinde_vfx", "fx": "flash",
  "at": "self", "r": 300, "ang": 60}`. `fx` is `flash` (`r`, `ang`: a muzzle flash throwing a fan of light - no
  hitbox outline), `dazzle` (on `at: "target"`), `release` / `fade` (a blade wave leaving the sword / burning out),
  `shade` (a violet copy of the caster's own sword attack striking the target, `i` alternates its side), `vigil`,
  `coil` (`tier`, `dur`), `lunge` (`len`, `speed`, `tier`: the streak follows the caster's blade as drawn on each
  screen), `cut` (`i`; violet with a `tier` below 2, else crimson), `land` (`tier`), `bond`, `blink` (`i`), `fall`
  `shot` (a pistol's muzzle flash) or `impact` (`"at": "target"` in a shot's `on_hit`: a small, quick strike along
  the shot - a white-hot point, a short needle, a few sparks; bigger on a crit, and a piercing attack's tracer runs
  on through). `at` is `self`, `target`, `pos` or `origin`; the numbers may be expressions.
  The effects sit on the weapons: the host sends where the caster's `muzzle`, `sword_tip` and `sword_base` sockets
  are in the cast's hit frame, every screen works them out again for the way it draws the caster (sheets or
  model), and lasting ones follow the sockets. They make no sound - sounds are ordinary `sound` effects next to
  them, so each belongs to a game moment.
- `"rules": {"quiet_attack_sets": ["vigil"]}`: no wind-up ring under basic attacks while one of these animation sets
  is on. Projectile looks `clorinde_shot` / `clorinde_bolt`: a tracer of light with a white-hot core, a needle head
  and a crackle of Electro (her pistol shots and Last Lightfall's).
- Her sheets have the crack under her feet as she lunges painted in; her 3D model (`--models`) doesn't, so `lunge`
  draws it only on screens that show the caster from its model (`unit.modelled()`). Shot flashes are never painted
  in: `shot` and `blink` draw them on every screen.
- `"rules": {"cast_clips": [{"slot": "e", "clip": "cast_e_recast", "to": "cast_e_pact", "if": "bond >= max_hp"}]}`:
  a cast in `slot` that would play `clip` (its `anim`) plays `to` instead while `if` is true when the key is
  pressed (her lunge at full Bond of Life).
- `"rules": {"trail_colors": {"": "#e8dcff", "cast_e_pact": "#ff8fb0"}}`: the color of the blade trail per clip
  name (without `@set` and `#variant`); `""` is every other clip.

Yareli's kit (`YareliKit`, `scripts/combat/yareli_kit.gd`; her bubble and vortex `scripts/combat/yareli_bubble.gd`,
`yareli_vortex.gd`; drawn effects, interface art and movement sounds `scripts/vfx/yareli_fx.gd`). She rides a
hover-board, Merulina, with a health pool of its own. Every number is in `characters/yareli/character.json`:
- `"rules": {"yareli": {...}}` turns the kit on:
  - `flow` {build 1.5, linger 0.5, crit 0.10, speed 60}: Critical Flow. `build` seconds of real movement (her
    position changing by at least `speed` units/s - a move order that moves nothing does not count) give `crit`
    critical strike chance; it lasts while she keeps moving and `linger` seconds after she stops.
  - `guardian` {attack_speed, duration, heal {minion, siege, monster, large, epic, champion}}: Merulina Guardian.
    When an enemy carrying her `sea_snare` mark is taken down she gains the attack speed and Merulina is healed by
    that share of her maximum. Lane minions (and pets) need her last hit, champions her kill or assist, monsters a
    kill by anyone on her team. Once for every death.
  - `charge` {max, min, decay_after, decay, gain {champion, large, minion, monster, structure}}: Toxocyst charge
    from basic attacks that land (training dummies count as champions). The counter `yareli_charge` holds it.
  - `board` {accel [from a standstill, at top speed], brake, arrive, overspeed, turn [at a standstill, at top
    speed] (radians/s), turn_free, turn_drag, carve_floor, leash}: how Merulina handles. She keeps a heading and a
    speed: she speeds up by `accel`, turns at `turn`, loses `turn_drag` of her speed for every radian she turns
    beyond `turn_free` radians/s (never below `carve_floor` of her top speed), brakes by `brake` when asked to
    stop and by `arrive` so that she comes to rest on a clicked spot, and sheds speed above her top speed (a slow)
    by `overspeed`. A point that lies inside her turning circle (close beside or behind her) is not circled:
    she brakes by `brake` until the circle fits and hooks onto it. Terrain takes away the speed that ran into
    it; a dash of her own turns her speed the way she dashed, a knockback ends it. A target she keeps while
    she is steered elsewhere is let go once it is `leash` beyond her reach.
- Effect types: `yareli_hit` (her basic attack's on-hit entry: charge), `yareli_overdrive`
  {shots_per_charge, fire_rate, duration, damage_mult, shot_speed, ricochet {range, ratio, speed}},
  `yareli_mount` {health, health_ratio, redirect, move_speed (fixed top speed), cooldown}, `yareli_dismount`, `yareli_bubble` {travel,
  min_travel, detect, hover, radius, launch_speed, chase_start, chase_accel, chase_speed, chase_time, leash, on_hit},
  `yareli_riptide` {radius, end_radius, ease, warn, pull, pull_speed [start, end], rest, effects} (the vortex contracts
  from `radius` to `end_radius` over `pull` seconds while its pull grows, both on a `t ^ ease` curve; only enemies
  inside the circle as it is at that moment are dragged; `effects` hit within `end_radius`) and `yareli_fx` {k, at}.
- While she rides, the kit's `move` hook moves her and runs her basic attacks, so neither an attack nor a cast
  ever stops her, and its `command` hook takes over move orders: a click or the movement keys keep the target she
  is shooting at (and a shot that is winding up) while it stays near. She only goes after a target on an attack
  order or an attack-move, which hold her at range. A bot's brain alternates walking and attacking; on the board
  the kit keeps its target (`atk`) while it sends her somewhere and keeps her gliding to its spot (`stand`)
  while it has her attack. Her riding attack clips are a list of nine: the kit picks the one whose upper body
  is turned to the target relative to the board's heading (ahead right hand, ahead left hand, 45 / 90 / 135
  degrees to her right, behind, 135 / 90 / 45 to her left), so the shot leaves along the pistol while the
  board keeps its course. The row is picked with the clip (`YareliKit.ride_aim`): during a shot the board may be shown
  yawed up to 30 degrees off its heading (it reads as carving to aim), whichever row puts the aim clip closest to the
  target, re-picked on the frame the shot leaves. The riding locomotion clips have `"blend": 0`.
- Merulina takes her share through the `absorb_damage` hook (see the hooks above). She is lost for the
  `cooldown` of `yareli_mount` when her health runs out, when Yareli dies or when she is dismissed (W's `mounted`
  variant, whose `cooldown_min` keeps ability haste away from it).
- Clients learn her state from `y_state` fx events; `YareliKit.view(champion)` is the same Dictionary on every peer
  (mounted, board_hp / board_max, charge, shots, over_until, guard_until, flow, snared ...).
- A `dmg_raw` value joins `dmg` in the context of a basic attack's `on_hit` effects: what the attack hit for
  before the target's armor (`dmg` is what it dealt).

Wynn's kit (`WynnKit`, `scripts/combat/wynn_kit.gd`; any character can use all of it):
- Effect type `channel`: the caster stands still and channels (Master Yi's W style).
  `{"type": "channel", "id": "my_channel", "interval": 0.5, "duration": 0, "first_tick": true, "tick_cost": [20, 25, ...],
  "effects": [...], "on_end": [...], "hold": "status id", "drag": {"speed": 150}, "bot_stop": "<expression>"}`.
  While it runs the caster has a `busy` status with the channel's `id`, so a `recast` with `"status": id` follows it
  and the ability's cooldown starts when the channel ends. `effects` run every `interval` with the cast's context;
  the first tick happens at once (`first_tick`, paid by the ability's own cost), every later one costs `tick_cost`
  mana, and the channel ends when the mana runs out. `duration` 0 = until stopped, otherwise duration / interval
  ticks. Any order (move, attack, stop, cast, item, summoner, ward, recall) ends it; casting the channel's own slot
  only stops it. Stuns (and suppression), silences, taunts, knockbacks, pulls, knockups and death end it too.
  `hold`: it ends once the target lost the caster's status with that id. `drag`: the target is moved toward the
  caster's cursor at `speed` units/s, stopped by walls (needs the rule `track_cursor`; bots drag toward themselves).
  `bot_stop`: bots stop when it is true. `on_end` runs however it ends (`end_reason`).
- Rule `ally_speed` {range 2000, angle 60, healthy [lvl 1, lvl 18], max [lvl 1, lvl 18], full_at 0.33}: moving toward an
  allied champion in `range` (within `angle` degrees of the movement) gives move speed, from `healthy` (ally at full
  health) rising evenly to `max` (ally at `full_at` health or lower); values grow evenly from level 1 to 18 and only the
  best ally counts. The current bonus (in %) is the counter `ally_speed`.
- Rule `bot_skip` ["e"]: bots never cast those slots.
- Rule `track_cursor` true (engine): the player's client sends its cursor to the host (`Champion.cursor_pos`) while the
  mouse moves, at most 10 times a second.

# Items

Every `.json` file in `items/` (subfolders allowed) is an item; the file name is its id. The host
sends its items to everyone, like characters. Press **P** (or the Shop button) to shop - in your
fountain or while dead (anywhere in Practice / the Training Arena). Keys **1-6** use item actives
(hold to aim, release to use). Selling refunds 70%.

```jsonc
{
  "name": "Kraken Slayer",
  "cost": 3000,                    // TOTAL cost; owned components are subtracted automatically
  "rarity": "legendary",           // basic | epic | legendary | mythic | boots | starter | consumable | jungle | transform
  "from": ["noonquiver", "cloak_of_agility", "recurve_bow"],   // recipe (item ids)
  "tags": ["Damage", "CriticalStrike", "AttackSpeed"],          // shop categories / bot builds
  "group": "lifeline",             // optional: only one item per group (string or list)
  "stack": 5,                      // optional: how many fit in one slot (potions)
  "charges": 2,                    // optional: uses per item; refilled in your fountain ("refill": false to disable); kept when empty
  "min_level": 9,                  // optional: level needed to buy (elixirs)
  "display": "counter('glory')",   // optional: number shown on the item slot (stacks)
  "limit": 1,                      // optional: max owned (default 1 for legendary/mythic/boots/jungle, else unlimited)
  "buyable": true,                 // false = can only be obtained via "transform"
  "stats": {"attack_damage": 40, "bonus_attack_speed": 0.3, "crit_chance": 0.2},
  "stats_mult": {"ability_power": 1.4},        // multiplies your total stat (Rabadon's)
  "mythic_stats": {"magic_pen": 5},            // mythic only: per other legendary item you own
  "description": "Extra rules text shown in the shop (optional).",
  "passives": [ { "name": "Bring It Down", "description": "...", "on": "attack", "every": 3, "effects": [ ... ] } ],
  "active": { "name": "Stasis", "description": "...", "cooldown": 120, "targeting": "self", "range": 600,
              "consume": false, "effects": [ ... ] },
  "short": "KS", "color": "#4fd6ff", "icon": "icons/kraken.png"   // optional looks: "icon" = picture; else a small drawn picture picked by
  // "glyph" (sword, greatsword, dagger, spear, bow, axe, hammer, book, rune, staff, wand, shield, armor, cloak, boots, potion,
  // crystal, gem, ring, orb, heart, ...; default: guessed from the tags) in "color"; setting "short" alone shows letters instead
}
```
- You can own only **one mythic**. Mythic items' `mythic_stats` are granted per other legendary.
- Only one item of each `group`, and one pair of `boots` (rarity boots).
- Stats may be expressions, re-evaluated 4 times a second: `"ability_power": "5 * counter('glory')"`.
- `passives` are triggers (see Passive triggers) plus `name`/`description`. A passive without `on` is
  just text. Passives with the same `"unique": "name"` don't stack (default: per item, so two copies
  of one item don't double up). Inside them `rank` = your level, so 18-entry lists scale by level.
- `active` works like an ability (targeting, range, indicator) and is used with the item keys (1 2 3 5 6 7 by default; 4 is the ward trinket) (`"while_dead": true` allows using it while dead; `"requires": "t_minion"` - an expression checked before the cooldown starts, e.g. only usable on minions).
  Consumables (`"consume": true`, default for rarity consumable) lose one charge per use.
- For an item active that should be blocked by spell shields, set `"spellshieldable": true` on its
  damage and buff effects. An `area` with `"filter": "large_minions"` selects only siege and super
  minions; their damage to structures can be scaled with `structure_damage_mult`.
- `{"type": "transform", "into": "muramana"}` inside a passive upgrades the item in place.

Examples in `items/`: `sheen.json` (Spellblade with marks), `kraken_slayer.json` (every 3rd attack,
per-target ramp), `thornmail.json` (`attacked`), `ludens_tempest.json` (`deal_damage` + chained area),
`rabadons_deathcap.json` (`stats_mult`), `zhonyas_hourglass.json` / `health_potion.json` (actives).

# Summoner spells

Every `.json` file in `summoners/` is a summoner spell (file name = id); players pick two in the
lobby and cast them with **D / F** (rebindable). The host sends them to everyone. A spell is an
ability (targeting, range, `cooldown`, `effects`, `requires`, `cast_time`, `start_effects`) plus:

```jsonc
{
  "name": "Ignite", "short": "IG", "color": "#ff7a33", "glyph": "flame",   // looks: "icon": "x.png", else a drawn "glyph" (item pictures), else "short" letters
  "description": "...",
  "cooldown": 180,                  // seconds (or an expression, e.g. "360 if time < 600 else 330")
  "targeting": "unit", "range": 600,
  "requires": "t_champion",         // checked before the cooldown starts
  "while_cc": false,                // legacy hint; instant summoners work through crowd control
  "while_dead": false,
  "bot": "kill",                    // how bots use it (below)
  "effects": [ ... ],
  "recast": { "name": "Dash", "status": "snowball_dash", "targeting": "self", "effects": [ ... ] }
}
```
- Most instant summoner spells work during attacks and crowd control, including suppression and displacement.
  Flash cannot be used while stunned or suppressed.
  They remain blocked by stasis and explicit `no_summoners`; movement effects are blocked by `pin`.
  Channelled summoners cannot start during stun, suppression, forced movement, another channel or
  attack/busy locks.
  Inside them `rank` and `level` are your level; `src_slot` is `"summoner"`.
- `recast`: while you have the status `status` (give it with a `buff` in the main spell, e.g. when a
  projectile hits), the slot casts the recast instead. The recast has no cooldown of its own -
  remove the status in its effects. See `mark.json` (ARAM snowball).
- A `cast_time` spell channels: a stun interrupts it and refunds half the cooldown; casting it again
  cancels it. See `teleport.json` (with `start_effects` marking the destination).
- `bot` hints: `escape` (Flash away when low), `defend` (self-cast when low and enemies are near),
  `kill` (on an enemy champion below 30%), `fight` (on a nearby enemy champion in a fight), `chase`,
  `cleanse` (when stunned/rooted/slowed), `mana` (below 25% mana), `travel` (Teleport from the
  fountain to the farthest allied tower), `smite` (a large/epic monster, or an enemy minion/summon, with <= 600 HP), `dash`
  (recasts). Anything else: bots don't use it.

Test them with the item test harness: `--summoners=flash,ignite --steps=sum:0,sum_self:1,sum_tower:0`.

## Testing items
```
godot --headless --path . -- --auto=practice --map=arena --itemtest=kraken_slayer,sheen
    [--char=gizmo] [--enemy=honk_lord] [--ally=mender] [--enemy_items=thornmail] [--level=11]
    [--steps=attack:4,cast:q,item:0,hurt:300,hurtm:300,enemy_attack:3,lowhp,kill,move:400,home,buy:boots,wait:2,stats]
```
prints every damage/heal/status/proc with the item that caused it. All steps are listed at the top of
`scripts/itemtest.gd` (allies, minions, crowd control, assists, levels, HP/mana, fountain...).
Item slots show passive cooldowns and `display` numbers automatically. In a Practice match you can
also press **F1** (level up), **F2** (+1000 gold), **F3** (reset cooldowns, refill mana), **F4** (max ranks).

## Sprites
Without a sprite you get a colored circle. Options:
- `"sprite": "body.png"` - one static image.
- A sheet with animations (rows of equal-size frames; facing right unless `faces_left`):
```jsonc
"sprite": {
  "sheet": "spritesheet.png", "frame_width": 32, "frame_height": 32,
  "scale": 2.4, "offset": [0, -10],
  "animations": {
    "idle":   {"row": 0, "frames": 2, "fps": 3},
    "walk":   {"row": 1, "frames": 4, "fps": 10},
    "attack": {"row": 2, "frames": 3, "fps": 14, "loop": false},
    "cast":   {"row": 3, "frames": 2, "fps": 8},
    "death":  {"row": 4, "frames": 3, "fps": 6}
  }
}
```
Only `idle` is required. See `honk_lord/` for a working example.

Sheets (PNG or WebP) are not loaded until a match needs the character, and then in the background, so a big set
of sheets doesn't slow startup. Selected sheets are prepared on the post-select loading screen, before
anyone can play. Small explicit portraits are preferable for the lobby; otherwise a symbol/cached preview
is used without decoding the idle sheet. The game can keep compressed copies for the graphics
card (README, "Loading"): nothing to do for you, but leave a pixel or two of empty space between frames so
neighbours don't bleed into each other.

### Directional sheets, more animations and transitions
Clorinde uses an 8-direction sheet set. The extra options for directional sheets:

```jsonc
"sprite": {
  "directions": 8,            // rows per animation: row 0 faces right, then clockwise (down-right, down...)
  "first_direction": 0,       // degrees of row 0, if your sheet starts elsewhere
  "scale": 2.3, "offset": [0, -15],
  "top": 34,                  // pixels from the frame center to the top of the head (health bar height)
  "blend": 0.12,              // seconds to cross-fade between animations / directions (0 = cut)
  "filter": "linear",         // smooth scaling for hi-res art (default "nearest", for pixel art)
  "shadow": true,             // draw the round ground shadow (turn off if the art has its own)
  "procedural_motion": false, // the bob/lean/squash the game adds (default: on for 1-direction sheets)
  "animations": {
    "idle":   {"sheet": "knight/idle.webp", "frame_width": 64, "frame_height": 94, "frames": 15, "fps": 12},
    "run":    {"sheet": "knight/run.webp", "frame_width": 94, "frame_height": 116, "frames": 15, "fps": 24, "speed": 340},
    "attack": [ {"sheet": "knight/melee.webp", "frames": 15, "fps": 24, "hit": 7}, {"...": "second swing"} ],
    "cast_r": {"sheet": "knight/front_flip.webp", "frames": 15, "fps": 22, "hit": 3, "land": 11}
  }
}
```
- Every animation can use its own `sheet`, `frame_width` and `frame_height` (the sprite-level values
  are the defaults). `row` + `start` pick the first frame; with `directions` the next rows are the
  other directions. The character stands at the center of each frame unless an `anchor` [x, y] says otherwise.
- **Animation names:** `idle`, `walk` and/or `run` (with `speed`, the move speed they were drawn for:
  the closer one is used, and its playback rate follows your speed), `attack` (one, or a list of
  swings that take turns), `attack_finisher` (an attack that sets off an "every N attacks" passive),
  `cast`, `cast_q` ... `cast_r`, `death`, and optional extras: `spawn` (start and respawn), `hurt`
  (flinch from a big hit while idle), `stun`, `guard` (idle while shielded), `recall`, `channel`
  (channeled summoner spells), `fidget` (now and then while idle). Missing ones fall back
  (no `cast_e` -> `cast`, no `stun` -> what you'd show otherwise).
- **Timing marks:** `hit` is the frame where an attack connects / a spell goes off. Frames before it
  are stretched to fit the windup (so attacks speed up with attack speed and line up with the damage)
  and the rest play at `fps`. For dashes, frames from `hit` to `land` are stretched over the dash.
- **Loops:** `idle`, `walk`, `run`, `guard`, `stun` and `recall` loop (`"loop": false/true` to change).
  `loop_from` plays the frames before it once as an intro, `loop_fps` sets the loop's speed and
  `pingpong` plays it back and forth.
- Moving or casting cancels attack animations right away (it may jump a little); everything else
  cross-fades over `blend` seconds.
- **Forms:** `"forms": {"weapon": {"idle": {...}, "run": {...}, "attack": {...}}}` are alternate sets
  that replace those animations while the unit's `sprite_form` hook names the form (a character kit
  installs it; Ava uses `block` and `weapon` for her greatshield / "WEAPON" stance). The pose cross-fades.
  A form may add clips under new names, say how tall it stands with `"top": 150` (health bar height, e.g. a
  rider), and its own clips find their sockets under `"<form>:<clip>"` in the socket file (`"mounted:attack#1"`).
- **Summons:** `"summon_sprites": {"jurgen": {...same keys as "sprite"...}}` gives a kit's summons
  (Jürgen, scarabs) a sheet; `idle`/`walk` are used while they move, and forms for other states.
  Ava's sheets are rendered with Blender from `tools/ava_sprites/` (see the comments there).
- **Recasts:** `cast_e_recast` (etc.) plays when an ability is recast; without it the recast uses `cast_e`.
  Like `attack`, any cast animation can be a list of variants that take turns.
- **Afterimages:** `"afterimage": "#b48cff"` (or `true`) on an attack/cast animation leaves a fading,
  tinted copy of the previous pose where she was whenever it starts - for snapping between poses or blinking.
  Such a clip also snaps to its facing: `turn_rate` doesn't turn it through the rows in between.
- **Animation sets:** a `buff` effect with `"anim_set": "vigil"` switches the sprite to its `@vigil`
  animations while the buff lasts: `idle@vigil`, `run@vigil`, `attack@vigil`, `cast_q@vigil`... replace
  the plain ones (anything without an `@vigil` version stays as is). When the set ends, `exit@vigil`
  plays once if you have it (e.g. holstering a weapon); `enter@vigil` plays when it starts (also when it
  replaces another set directly; the newest buff's set wins). Charged abilities take an `anim_set` too.
- **Named clips:** any extra clip (e.g. `q1`, `parry`, `bomb_throw`) can be played by an ability's `"anim"`,
  the `animation` effect's `clip` or a kit's `play_clip`; it follows the same `hit` / `land` timing rules.
  `fidget` can be a list (they take turns).
  `"ignore_cc": true` keeps that action clip visible instead of the stun clip; this is visual only,
  not CC immunity. A kit still owns whether the action continues (Shadowsniper's committed strikes).
- **Walking transitions (optional):** `run_start` (pushing off into a run), `run_stop` (settling after a
  run) and `turn` (a sharp change of direction, drawn as a clockwise pivot on screen; add `turn_ccw` for the
  counter-clockwise one) play once over the real movement - nothing waits for them - and only outside animation
  sets.
- **Sprite in its own file:** `"sprite": "sprite.json"` reads the whole sprite block from that file in your
  folder (handy when a script writes it, like Link's Blender pipeline).
- **Feel (optional, Link uses all of them):**
  - `"turn_rate": 1440` (degrees per second): the sprite turns through the rows in between instead of snapping to
    the new facing (visual only; hits use the real facing). `"blend_out": 0.16`: the cross-fade when walking cuts
    an action short (default `blend`).
  - `"strike": N` on an attack or cast clip (N < `hit`): frames before `strike` fill the windup with an ease-out
    (a quick coil, then a slow creep), and frames `strike`..`hit` play at the clip's own `fps`, ending exactly on
    the hit - the blade snaps instead of drifting at slow attack speeds. Without it the windup is spread evenly.
  - `"move_variant": "boomerang_catch_run"`: played instead while the unit is moving (e.g. a catch over running
    legs). `"while_moving": true`: walking never cuts this clip (upper-body actions over moving legs).
    `"blend": 0` on a clip: the cross-fade into it (and between its direction rows) in seconds instead of the
    sprite's own `blend` - 0 for loops the game switches between often (Yareli's riding clips), so no ghost of the
    previous pose shows.
  - A cast's pose is never held while the unit walks away after the cast went off: the clip fades into the run
    (clips with a `land` mark still finish their committed part).
  - `fall`: shown while the body is up in the air (a jump arc) with nothing else to play, outside animation sets.
  - `"sockets": "sockets.json"`: per clip, direction and frame, where named points of the drawing are (`sword_tip`,
    `sword_base`, `hand_item`, `item_tip`, `shield`, `bow`, ...): `{"version": 1, "names": [...], "clips": {"attack":
    {"frames": 14, "d": [[x, y, z for each name, for each frame] per direction]}, "attack#1": ...}}` in sheet pixels
    relative to the anchor (`z` = depth, + toward the camera). A clip entry can add `"blade": {"sub": 4, "from": f0,
    "to": f1, "d": [[tip xyz, base xyz per sample] per direction]}` (`sub` samples per frame). Kits read them with
    `unit.socket(name)` (where it is drawn now), `unit.action_socket(name)` (in the hit frame of the action shown:
    where a thrown thing leaves the hand), `unit.weapon_tip()` and `unit.socket_offset(clip, frame, row, name)`; basic
    attacks use them for `lunge` and `impact`. Link's Blender pipeline writes them (`characters/link/art/`).
  - A socket named `muzzle` is where ranged basic attacks leave from (in the attack clip's hit frame); without
    one they start at a fixed spot beside the body. `unit.action_point(name)` gives a kit any socket in the hit
    frame of the latest attack or cast, worked out from the clip data alone (safe on the host).
  - `"trail": {"from": 2, "to": 5, "fade": 0.12, "width": 0.6}` on a clip with `blade` sockets: a ribbon follows
    the blade over those frames, fades out in `fade` s (holding still during hit-stop) and is drawn behind the
    sprite where the blade is behind the body. A kit's `trail_color`(unit, clip name) -> Color hook colors each
    swing (asked once when it starts).
  - `"aim": ["sword_base", "sword_tip"]` on an attack/cast clip of a directional sheet: a pose drawn in 8
    directions points the weapon up to 34 degrees away from where the cast really goes (the directions are 45
    degrees apart, and seen from above at an angle the diagonal ones lie flatter still), so a thrust looks skewed
    against its own dash. With `aim` the sprite is turned about the unit's position until the line from the first
    socket to the second (averaged over the clip's `hit`..`land` frames) points exactly along the cast; the row
    shown is the one that needs the least turning. The turn holds up to `land` (`hit` without one), then eases
    back upright over the rest of the clip. Sockets, blade trails, afterimages and `from_socket` turn with it.
    Meant for thrusts and dashes; a standing pose would look like it is leaning. (Clorinde's lunge.)
  - With a 3D model (`--models`, see "Models") the sprite keys above stay in charge, and three things get better:
    - `"facing": "screen"` in `model.json`: the model turns freely (no 8 directions) and so that it *looks* along
      the unit's facing on screen. The sheets' camera looks down at an angle, which flattens every direction but
      left and right - a model turned 45 degrees looks like 34 - while shots and dashes cross the screen
      undistorted; turned a little further, she points her pistol where the shot goes.
    - Sockets and blade trails follow the model to any facing. The rows of a sheet are one pose seen from all
      around, so the nearest row's points are turned about the upright axis to where the model faces (`unit.socket`,
      `action_socket`, `action_point`; `socket_offset` and `blade_path` take the turn as `yaw`), and between two
      frames they are where the model's pose is.
    - An `aim` clip turns the model itself until its two sockets are seen along the cast: the picture is not
      turned, so she stays upright and her shadow stays on the ground.
    - A change of clip moves the bones from the pose they are in to the new clip over the sprite's `blend`
      (`blend_out` when walking cuts an action) instead of cross-fading two pictures. Clips with an `afterimage`
      still snap into their pose.
- **Checking sizes:** run with `--debug_hitboxes` (any mode, dev only) to see every unit's radius and body box, the
  melee attack reach, the blade path of the clip shown with its hit-frame tip, and the true area of a cast or
  charge in progress (inner ring: the ability's radius; outer ring: where a champion's center is still hit).

Clorinde (`clorinde/`) is pre-rendered from a 3D model that is built, rigged and animated entirely by
Python scripts for Blender 4.5 (`clorinde/art/`, see the header of `clorinde_render.py`), then packed
into sheets by `clorinde_sheets.py` - a template for making your own 3D-rendered character. The same scripts
write her `sockets.json` (muzzle, blade tip and hilt, chest) and the blade paths of her sword clips; rendering
only some clips and packing leaves the others as they are. `clorinde_sounds.py` synthesizes her sounds.

### Models (a trial: `--models`)
A character whose sheets are rendered from a 3D model can bring the model along, and the game started with
`--models` (`Play.bat --models`) draws it live instead of the sheets: sharp at any zoom, a few megabytes instead
of hundreds of megabytes of video memory, at about 0.2 ms a frame for every model on screen. `--models=smooth`
also lets it face exactly where the unit faces instead of along one of the sheet's directions (`"facing": "screen"`
in `model.json` does it for that character; see the list above). Clorinde is the one character that has a model so far.

Everything else stays with the sprite: the unit runs its sprite logic as always and the model is posed at the
frame a sheet would show (between two frames where the clip's clock allows), so `hit` marks, wind-ups, sockets
and trails come from the sheets (turned to where the model faces). The sheets are still needed - as the fallback without `--models`, for any
clip the model has no animation for (those are loaded the first time one is shown), and for portraits.

What the folder needs:
- **`model.json`** (found by its name; `"model": "other.json"` in the sprite block names another file):
```jsonc
{
  "file": "model.glb",
  "keys_per_second": 30,       // an animation has one key per sheet frame, this many a second
  "frame": 320, "ortho": 4.2857,   // the sheets' uncropped frame in pixels, and its width in meters
  "tilt": 48, "target": 0.85,  // the camera: degrees from straight down, and the height it looks at
  "anchor": [160, 207.2],      // the pixel of that frame where the feet (the model's origin) are
  "facing": "screen",          // optional: turn freely instead of along the sheet's directions
  "pistol": ["Pistol"], "holster": ["Holster"],   // meshes shown / hidden on the frames listed below
  "clips": {"idle": {"frames": 20, "fps": 10, "loop": true, "pistol": [0, 0, ...], "hidden": [0, 0, ...]}}
}
```
  The camera is orthographic, stands in front of the model (+Z in the file) and looks down at it; direction 0
  of the sheets is the model facing +X. `clips` is keyed like the animations; `pistol` and `hidden` (the whole
  model is not drawn) have one entry per frame and may be left out.
- **`model.glb`**: a glTF 2.0 binary (at most 8 MB, like every file of a character) with one skin and one
  animation per sheet, named like the sheet file without its extension (`sprites/cast_q_vigil.webp` ->
  `cast_q_vigil`); a looping one has one more key at its end, equal to its first. The meshes carry no
  materials - the game shades them itself (`ModelView.SHADE`) from what each face has in its corners:
  - vertex colour `COLOR_0`: the colour, as it looks on screen;
  - `TEXCOORD_0`: (how strongly the face catches the rim light, how strongly the highlight), each 0..1;
  - `TEXCOORD_1`: (0 = shaded, 1 = glowing, 2 = outline, how strongly it glows). An outline is a slightly
    bigger copy of a part turned inside out (Blender's Solidify with flipped normals).
  Keep the number of meshes small (Clorinde has three: body, pistol in hand, pistol on the hip): each one is
  skinned and drawn on its own, and that, not the number of triangles, is what a model costs.

`characters/clorinde/art/clorinde_gltf.py` writes both files from the same model and clips the sheets are
rendered from:
```
blender -b --factory-startup -P art/clorinde_gltf.py -- <path to characters/clorinde>
```
Run it again whenever the model or a clip changes (and render the sheets as usual). What a model does not do
yet: effects painted into the sheets (flashes, slash crescents) are not part of it, afterimages and a kit's
copies of the sprite follow the live model instead of holding a pose, and its ground shadow is the model's
outline laid flat.
- **Clip variants:** a kit's `clip_variant` hook can add a suffix to a cast animation's name; G.'s kit
  plays `cast_q_emp` ... `cast_r_emp` once that ability is empowered (falls back to `cast_q` if missing).
  His R spin uses the forms `spin` / `spin_emp` (rule `"sprite_spin": "r"`: while R's recast is open).
  G.'s sheets come from `tools/g_sprites/`.
- Sion's sheets are rendered from a rigged, animated glTF model (`sion.glb`) by `tools/sion_sprites/`: `clips.py`
  says which span of which of the model's animations each sheet samples and its timing marks, `sion_blender.py`
  renders them (`probe` finds where an attack lands), `pack.py` writes the sheets and `sion/sprite.json`.
  SionKit's `sprite_form` switches to the `charge` form while R runs and to `zombie` (no axe) while he is risen.

Lilly of the Veil (LillyKit, `scripts/combat/lilly_kit.gd`; zombies `scripts/units/lilly_zombie.gd`, the controlled
zombie `scripts/units/lilly_thrall.gd`, drawn effects `scripts/vfx/lilly_fx.gd`). Her `"rules"`:
- `necromancer` {mark, mark_time, rise_range, hunt, max [per level], zombie {...}}: a non-epic enemy unit that dies
  carrying her `mark` within `rise_range` of her rises as a zombie (`lilly_zombie`); past `max` the weakest one
  crumbles. Every zombie key is an expression read with **her** as the caster (`level`, `ap`, `bonus_hp`,
  `bonus_ad`), refreshed while it lives: `max_hp`, `attack_damage`, `attack_speed` (+ her bonus attack speed with
  `owner_attack_speed`), `armor`, `magic_resist`, `move_speed`, `hunt_speed` (extra uncapped speed toward enemies
  hunted by her E), `mark_chance` (a zombie hit marks the enemy), `onhit_scale` (her item on-hit effects at that
  strength), `gold`, `leash`, `stay`, `aggro_range`, `reach`. Zombie hits are her ability hits (`ability: zombie`).
  Enemies with her `hunt` status draw every zombie (champions first, split evenly, no leash).
- `cards` {slot, load_time, projectile_speed, projectile_size, list, cards {id: {name, short, color, vfx, tip,
  effects, on_kill}}}: the W card game. Press draws two random cards, release picks the one on the cursor's side
  (pays the cost), a second press loads it into the next basic attack for `load_time` s (the attack flies as the
  card, sprite `cards/<id>.png`, and runs the card's `effects`; `on_kill` runs when that attack killed). The
  cooldown starts when the card is thrown, discarded or lost on death. Counter `lilly_force` (1-6) forces the
  left card in tests.
- `thrall` {slot, mark, control, duration, cast_every [min, max]}: a champion or epic monster that dies with the
  `mark` rises as a controlled zombie (`lilly_thrall`) that copies its stats, items and safe abilities, casts one
  at random every few seconds and lasts `duration`; the slot's recast (status `control`) orders it.
- Effects it adds: `lilly_card` (a card's hit), `lilly_saw` (split cards: `amount`, `split`, `range1`, `range2`),
  `lilly_bounty` (gold for a kill: `champion`, `large`, `small`), `lilly_order` (`pick`: the thrall attacks the
  enemy near the point or walks there) and `lilly_vfx` (`fx`: `x` (`len`, `w`, `r`, `rot`), `rise`, `crumble`,
  `thrall`, `e_line`, `e_hit`, `hunt`, `r_mark` (`dur`), `revive`, `order`; `at` self/target/pos).
- Card art: `characters/lilly/cards/*.png`, drawn by `tools/lilly_cards/make_cards.py` (Pillow).

## Testing your character
Run the self-test, which casts each ability at a training dummy and prints damage dealt:
```
godot --path <project folder> -- --auto=practice --map=arena --selftest --only=my_character
```
Ava, G. and Sniff have scripted tests with the expected numbers in `characters/ava/TEST.md`,
`characters/g/TEST.md` and `characters/sniff/TEST.md`. Extra itemtest steps for kits: `counter:ID=V`, `cmdarg:NAME=ARG` (e.g.
`cmdarg:rank_up=q`; several arguments separated by `/`, e.g. `cmdarg:select_variant=e/boomerang`), `kit` (prints counters,
offers, marks and badges).

For combos, the item test harness also works without items and logs every hit, heal, status and
Bond of Life change, e.g. Clorinde's Night Vigil loop (`behind` puts a dummy behind the enemy to
check piercing, `cast:e` during Vigil recasts):
```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=clorinde --level=11
    --steps=behind,cast:e,attack:2.4,cast:e,stats
```
Or just pick Practice, choose the Training Arena map and hit the dummies (they show DPS).

Null has scripted tests in `characters/null/TEST.md`. To test against jungle monsters (damage caps), the
itemtest steps `monster:KIND` (e.g. `monster:red_brambleback`, spawned where the enemy stands; the enemy
steps away), `mcast:q`, `mattack:S` and `mhp` cast at, attack and print that monster.

Lilly has scripted tests in `characters/lilly/TEST.md`. Itemtest steps added for her (any character can use
them): `release:SLOT/DX` (let go of a `press_cast` key with the cursor DX left/right of the enemy), `minions:N` (N
enemy melee minions in a ring around the enemy), `kill_minions` (A kills them), `cast_ally:SLOT`, `kill_ally`, `ally_hp` (with `ally`),
`aim_at:SLOT/X/Y` (cast at a point relative to A; an open recast keeps its cooldown). `summons` also prints
each summon's attack damage, attack speed, resistances, speed and target.

### League unit calibration: Prism Gauge

Select **Prism Gauge** in Practice. Use **F4** to unlock all four probes, then hold their
keys to show the ranges. The Training Arena is useful for dummy testing; use the
**Bridge** for the full 3340-unit beam (the arena is only 2880 units wide).
Measure in world units, not screen pixels, with no items or speed buffs and away from the fountain.

| Measurement | Lux reference | Prism Gauge |
|---|---:|---|
| Gameplay radius | 65 | 65 |
| Pathing radius | 35 | 35 |
| Selection radius | 100 | 100, before input tolerance |
| Unmodified walking speed | 330 units/s | 330 units/s |
| Basic attack range | 550 | 550 edge-to-edge; add both gameplay radii for center-to-center reach |
| Q / W / E / R nominal range | 1175 / 1150 / 1100 / 3340 | Same; Q/W measure projectile center travel, E measures distance to the circle center, R measures beam segment length |

Sources: [Meraki champion stats](https://cdn.merakianalytics.com/riot/lol/resources/latest/en-US/champions/Lux.json)
and [CommunityDragon spell data](https://cdn.communitydragon.org/latest/champion/lux/data).

Author movement speed, radii and ranges directly in world units. In the normal speed band
(220-415), a champion covers its move speed in units each second on clear ground. `size`
multiplies gameplay and pathing radii, but not selection. This is a shared unit scale, not
a simulation of League's map grid, camera, or per-spell hit and timing rules.

```sh
godot --headless --path . -- --auto=practice --map=bridge --char=prism_gauge --selftest=league_units
```

### Scripted tests for Wynn
`characters/wynn/TEST.md` lists them with the expected numbers. Itemtest steps added for her (any character can use
them): `vcast:q/DEG` (a `vector` cast: first point on the enemy, direction DEG degrees), `cast_at:e/DX/DY` (cast at a
point relative to A), `cursor:DX/DY` (A's cursor), `ally_at:DX/DY` and `ahp:F` (move the ally / set its HP),
`walk:DX/DY/S` (A walks there for S seconds, printing its move speed), `astat` (A's statuses, recasts, cooldowns,
mana) and `vis:DX/DY` (does A's team see that point).

### Scripted tests for XxTheRealShadowSniperKing2(FirstWasTaken)xX
`characters/shadowsniper/TEST.md` lists them with the expected numbers. Itemtest steps added for them (any
character can use them): `eface:DEG` (the enemy looks toward DEG degrees), `eshield:X` (the enemy shields
itself), `estat` (the enemy's statuses), `tp:X/Y` / `etp:X/Y` (teleport A / the enemy, e.g. next to a wall),
`wall` (is A inside a wall) and `tips` (A's tooltips as the HUD fills them in).

### Scripted tests for Nad
`characters/nad/TEST.md` lists them with the expected numbers, and `--char=nad --selftest=nad` checks them
automatically. Itemtest steps added for her (any character can
use them): `cast_self:r` / `cast_ally:r` (cast on yourself / on the `ally`, for `ally` and `champion` targeting),
`cast_beyond:w=D` (cast at the spot D units past the enemy, seen from A; negative = in front of it) and `walls`
(the `wall` effect's walls standing right now). `--aitest=watch` reports also count every champion's casts per slot.

### Scripted tests for Clorinde
`characters/clorinde/TEST.md` lists them with the expected numbers; `godot --headless --path .
res://tests/clorinde_rework.tscn` checks them. With a window (not `--headless`), `--char=clorinde
--selftest=clorinde_show --shot=C:/tmp/show` saves screenshots of every ability in motion (`--show=q,w,...` picks
stages, `--show_dir=DEG` turns the scene, to check that effects sit on her weapons from every side).

### Scripted tests for Link
`--char=link --selftest=link_engine` checks the generic engine features first used by Link (recast chains,
charged abilities, selectable variants, pin, `while_cc` / `buffer`, interception and reflection, defender hooks,
named clips, arcs, curated builds, `bot_pick`, and the feel features: `strike` timing, attack `windup_ratio` /
`lunge` / `knock`, sockets, blade trails, `turn_rate`, no-skate casts, `while_moving`, `warp` and the slow-motion
look) on stock characters and the local Link; `--char=link --selftest=link` checks his kit (passive, combo, the
Great Spin's growth and auto-release, shield and parry, every gadget's wind-up and their interactions, the
boomerang catch, the Fairy, Aerial Focus bullet time, the Light Arrow, river ice). See `characters/link/TEST.md`
for those and a hands-on checklist.

### Scripted tests for Yareli
`characters/yareli/TEST.md` lists them with the expected numbers. `godot --headless --path . res://tests/yareli.tscn`
checks her kit (`-- --only=ride,snare` runs some groups), `res://tests/yareli_art.tscn` her clips, sockets, sounds
and icons, and with a window `res://tests/yareli_show.tscn -- --shot=FOLDER` saves screenshots of every ability.
`res://tests/yareli_handling.tscn` prints how the board handles with the current `board` numbers (launch, stop,
turns, near spots, hops; `-- --map=rift` for routes through terrain) - run it before and after changing them.

## Darkrai's kit (parts any character can use)

Darkrai (DarkraiKit, `scripts/combat/darkrai_kit.gd`; drawn effects `scripts/vfx/darkrai_fx.gd`; sprite sheet and
portrait made by `tools/darkrai_sprites/make_sprites.py`). Generic engine parts he added (any character can use them):
- **Sleep.** Status types `drowsy` and `sleep` (crowd control: tenacity shortens sleep, cleanse and crowd-control
  immunity work). A `drowsy` unit is slowed more and more (0 up to its `slow`) and falls asleep when it runs out (not
  when it is removed). A sleeping unit can't move, attack or cast. Any hit wakes it except damage over time and hits
  with `"no_wake": true` (a `damage` key). Waking runs the sleep's `on_wake` effects as whoever put it to sleep, aimed at
  the woken unit, and gives it a `woke` mark for 0.33s (`t_has_any('woke')`). Expressions: `t_has('sleep')`,
  `t_has('drowsy')` (from anyone). Effects (added by DarkraiKit): `{"type": "drowsy", "duration": 1.4, "slow": 0.3,
  "sleep": 2.25, "on_wake": [...]}` and `{"type": "sleep", "duration": 1.5, "on_wake": [...]}`. Flags `Unit.F_SLEEP` /
  `F_DROWSY` give clients the status icons and the drawn Z's.
- Status types `no_items` (no item actives) and `no_cast` (no abilities; not crowd control), as effects of the same name.
- `rise` {duration, add {stat: value}, on_end}: the caster channels while it may move (gets the stats, can't attack or
  cast); stuns, silences, taunts, sleep, stasis, knockups and knockbacks cancel it (no `on_end`). `on_end` runs where the
  caster is when the time is up, aimed like the cast.
- `grow_area` {offset, radius, grow_time, center_radius, effects, center_effects, affects}: a circle `offset` ahead of the
  caster grows to `radius` in `grow_time` and hits each unit once as its edge passes; units within `center_radius` of
  the middle get `center_effects` instead.
- `dream_eater` {appear_delay, hit_delay, wait_max, hit, heal_ratio, speed, speed_time} on a `unit` ability: the caster
  vanishes (untargetable, unseen), appears next to the target `appear_delay` after the cast (or the moment a `drowsy`
  target falls asleep, or where it died), runs `hit` on it `hit_delay` later (always lands), heals for `heal_ratio` of
  the HP it took and gets `speed` move speed fading over `speed_time`.
- Ability key `target_if` (an expression the target must pass) and the `cast_slot` kit hook (1 = the kit cast it,
  0 = refused, -1 = normal cast) are the same as in Lilly's package; `rules.track_cursor` (the client keeps the host
  told where the cursor is, `Champion.cursor_pos`) is the same as in Wynn's.
- Kit hook `move`(ch, delta) -> bool: the kit sets `ch.velocity` itself and move orders are ignored while it returns true.
- `"rules": {"shadow_travel": {...}}` (his W, read by DarkraiKit): `slot`, `tick` / `tick_cost` (mana per tick),
  `combat_time`, `near_range` / `near_time`, `accel` (speed per second toward the cursor), `top_bonus` (top speed =
  normal speed x (1 + this)), `queue_time`, `resurface_time`, `coast_time`, `ooc_action` / `ooc_hurt` / `ooc_reset`
  (out of combat) and the counters `act_counter` / `hurt_counter` his passive sets (`"set": "time"`). Expressions use
  W's `rank`.
- `darkrai_vfx` {fx, at, r, ang, dur, len}: one of his drawn effects (`q`, `void`, `w_in`, `w_out`, `vanish`, `appear`,
  `strike`, `queue`). The look (smoke, pale mask, red eyes) lives only in `darkrai_fx.gd` and the sprite sheet, so it
  can be swapped without touching the gameplay.
- Scripted tests: `characters/darkrai/TEST.md`. Itemtest steps added for him: `cursor:X/Y` / `ecursor:X/Y` (A's cursor
  relative to A / the enemy), `astat` (A's statuses, speed, targetable, seen by the enemy), `eact:S` (the enemy walks
  back and forth) and `ehit:X` (the enemy takes X magic damage from A).
