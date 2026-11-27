# Notes for an AI assistant merging these changes

Goal: add Ava and G. to a (possibly newer) copy of LeagueGatheringOfAether (Godot 4, GDScript),
and keep every upstream change. `changes.patch` / `changes.bundle` are the ground truth;
`files/` holds the final version of each touched file. Use this file to understand **intent**
so you can re-apply a change by hand when the upstream code has moved.

## Rules for merging

- Every change is **additive**: new hooks, new `match` branches, new optional JSON keys.
  On a conflict, keep both sides. Don't drop upstream code to make ours fit.
- Characters without the new JSON keys must behave exactly as before. Every hook is guarded with
  `hooks.has(...)` or a default value.
- Files that are brand new can be copied as-is from `files/`: `scripts/combat/kits.gd`,
  `ava_kit.gd`, `g_kit.gd`, `tether.gd`, `scripts/units/jurgen.gd`, `scarab.gd`, `characters/ava/**`,
  `characters/g/**`, `tools/**`.
  Copy the `.uid` files next to their scripts too, or let Godot regenerate them.
- After merging, run `godot --headless --path . --import` (rebuilds the `class_name` cache;
  without it, parse errors like "Identifier Kits not declared" appear).
- Verify with `godot --headless --path . -- --auto=practice --map=arena --selftest`. There must be
  no `SCRIPT ERROR`, and both `ava` and `g` must appear.
- Deeper check with the item-test harness:
  `-- --itemtest= --char=g --level=11 --steps=feed:60,kit,empower:q,kit`
  (see the header of `scripts/itemtest.gd`).

## Engine changes, file by file

### scripts/combat/kits.gd (new): character kit registry
The core never names a character. Kits (`AvaKit`, `GKit`, listed in `Kits._kits()`) register:
- custom effect types (`add_effect`), used by `Effects` when a `type` is unknown;
- entity kinds (`add_entity`), used by `World.spawn` when a kind is unknown;
- fx kinds (`add_fx`), used by `FxPlayer.play` in its default branch;
- commands (`add_command`), used by `Champion.command`;
- scoreboard rows (`scoreboard_rows`), drawn by the HUD.

`Kits.install(ch)` runs in `Champion.setup` and fills `ch.hooks` (a Dictionary on `Unit`).

Hooks a kit may set, and where they are called:

| Hook | Called from |
|---|---|
| `tick(ch, delta)` | `Champion._think` (host, every physics tick) |
| `item_stats(ch, st, mult, item_res)` | `Champion._extra_stats`, after items |
| `command(ch, cmd, args) -> bool` | `Champion.command` |
| `kill(ch, victim)` | `Champion.on_kill` |
| `guard_hit(u, src, hit)` | `Unit.take_damage` when a `guard` status absorbs a hit |
| `ally_damage(ch, victim, dealt)` | `Unit.take_damage` on friendly fire |
| `ally_kill(ch, victim)` | `World` kill handling when a teammate executes an ally |
| `draw(ch, node)` | `Champion._draw_overlay` |
| `sprite_form(u) -> String` | `Unit._update_sprite`: switches between animation sets ("forms") |
| `clip_variant(u, key) -> String` | `Unit._action_clip`: suffix such as `"_emp"`; tried before the plain clip |

### scripts/units/unit.gd
- `hooks` dictionary and the hook calls listed above.
- Sprite forms: `_sprite_base`, `_sprite_form` and `_set_sprite_form(form)`. SpriteFrames hold
  form animations as `"form:anim"`. In `_action_clip`, the `clip_variant` lookup sits **between**
  the recast lookup and `_clips(k)`.
- New statuses: `guard` (flat/percent damage cut and an attacker slow, ignored by true damage)
  and `taunt` (forced target, see `taunted_by()`). `can_cast(over_attacks := false,
  during_dash := false)` also returns false while guarded or taunted. Keep upstream's parameters.
- `take_damage`: credit for summons goes through `_credit_of(src)`. The friendly-fire path uses
  `if src != null and not friendly` and keeps any upstream rune hooks.
- `aggro_priority` (float, default 0) is added to the target scores in `minion.gd` and `tower.gd`
  (Jürgen draws aggro).

### scripts/units/champion.gd
- Empowered abilities (G.): `empower_points`, `empowered` {q,w,e,r}, `add_empower_points`,
  `can_empower`, `empower(slot)`, `base_ability(slot)`. An ability's `"empowered"` sub-dictionary
  overrides its values once empowered. `trigger("empower")` fires on use.
- Passive `"display"` expression → `passive_display` (number on the passive icon).
- `cast()`: Ava's `free` / `ignore_cooldown` / `disabled_slots` logic sits next to upstream's
  `can_cast(over_attacks, during_dash)`.
- Network state (`net_state` / `apply_net_state`): our empower data (6 entries) is appended **after** the upstream entries.
  If upstream appends more, keep our block last and update the reading code the same way.
- `"rules": {"role": ...}` overrides the bot role guess.
- Item stats may be expressions (Ava's heavy armour). The extra armour/MR goes through the
  `item_stats` hook.

### scripts/content.gd
- Sprite `"forms"`: alternate animation sets (`_sprite_anims` helper).
- `def.summon_sprites` + `Content.summon_sprite(char_id, name)`: sheets for summons (Jürgen, scarab).
- Parses `"empowered"` ability variants, the passive `"display"`, and the `empower_point` effect.
- `FORMULA_WORDS` gains `empowered` and `rank_of`. Expressions may call `empowered('q')` and
  `rank_of('q')`.

### scripts/combat/effects.gd
- New effect types: `empower_point`, `guard`, `taunt`, `tether` (spawns `Tether`).
- `area` accepts `inner_radius`: only units at least that far away get hit (a ring or cone edge).
- `vfx` kinds: `telegraph` gets `angle`/`inner` (cone warning), plus new `particles` (`style`:
  `sparks`, `embers`, `debris`, joined with `+`).
- `Effects.fill_text(text, ctx)` fills `{expression}` placeholders in tooltips.
- Projectiles accept `hit_radius` and `stop_on_champion`.

### scripts/vfx/fx_player.gd
- Any hit/blast vfx style may carry particle extras: `"slash2_c2+sparks+embers+debris"`.
  `FxPlayer.extra()` plays them. The base style is the part before the first `+`.
- `particles` fx event; `kill` fx shows "executed by" (Ava).
- The default branch forwards unknown kinds to `Kits.play_fx`.

### scripts/world/world.gd
- Ability key input: abilities with `"cast_on_release": true` (G.'s Q) show their range while the
  key is held and cast on release, unless the player chose "normal" cast mode (`_casts_on_release`).

### Smaller generic additions (used by G. and Sniff)
- `disarm` effect/status (`effects.gd`, `content.gd` EFFECT_TYPES, `Unit.can_attack`): no basic attacks.
- `vfx` telegraph `"follow": true` (`effects.gd`, `fx.gd` `_process`): the warning circle follows its caster.
- Projectiles (`effects.gd` spawn data, `projectile.gd`): `sprite_size`, `spin` (deg/s), and `"return_hits": false`
  for a visual-only boomerang return (`_turn_back`, on_end runs at the turn via `_run_end`).
- `attack_override` may return `"finisher_anim": true` (`unit.gd` attack start): plays `attack_finisher`.
- Sniff's kit: `sprite_form` hook returns "red" / "black"; stacks from towers and every 30 CS (`cs_every`).
- Sprites are packed at full render resolution (Ava 256 px cells scale 1.15, G. 320 px scale 1.45,
  Sniff 320 px scale 1.0); the pack scripts write frame sizes into character.json themselves.
- `spawn("tether")` plus a `Kits.new_entity(kind)` fallback before "Unknown entity kind".
- Kill handling: if a teammate dealt the killing blow (Ava's execution), the `ally_kill` hook
  runs, the `kill` fx carries `"x"` (the executor), and no gold goes to that teammate.

### scripts/ui/hud.gd
- **UP** buttons above Q/W/E/R when an empower point is available. Alt + key also empowers;
  `controls.gd` binds Alt, and Ctrl stays level-up.
- GKit's `slot_offers` / `slot_marks` / `slot_badges` (choice buttons, empowered marks, badges)
  and Ava's scoreboard checkbox rows (`_score_boxes`, `_draw_kit_rows`).
- Tooltips use `Effects.fill_text` and show the empowered text.
- Telegraph cones draw the `inner` edge.

### Smaller files
- `scripts/units/summon.gd`: `follow_recall` and `on_owner_recalled()`.
- `scripts/combat/fx.gd`: cone telegraph with an inner edge.
- `scripts/combat/projectile.gd`: `hit_radius`, `stop_on_champion`.
- `scripts/ai/bot_brain.gd`, `bot_kit.gd`: bots spend empower points (order r, q, e, w);
  `taunt` counts as a stun for dodging.
- `scripts/itemtest.gd`: new steps `feed:N`, `empower:q`, `counter:ID=V`, `cmdarg:NAME=ARG`, `kit`,
  `summons`.
- `scripts/ui/lobby.gd`: ability tooltips through `Effects.fill_text`.
- `characters/MODDING.md`: documents all of the above (empowered, forms, summon_sprites, clip
  variants, particles).
- `Play.bat` and `Share.bat` / `tools/share.ps1`: launcher and share zips. `Export-Changes.bat` /
  `tools/export_changes.ps1`: builds this package. `README.md`: a "Share with other devices"
  section and the Alt key.

## Characters

- `characters/ava/character.json`: uses `AvaKit` through `"rules"`. Summons are the `jurgen` and
  `scarab` entities (`scripts/units/*.gd`), and the W tether is the `tether` entity.
  `characters/ava/TEST.md` lists manual tests.
- `characters/g/character.json`: uses `GKit` through `"rules"` (`kill_stacks`, `stack_stats`,
  `sprite_spin`, ...). Empowered values are `counter('emp_x') > 0` expressions. The animation
  variants `cast_x_emp` are picked by the `clip_variant` hook; `forms.spin` / `forms.spin_emp`
  are used while R spins. `characters/g/TEST.md` lists manual tests.
- `specs/*.txt` are the original design notes. The JSON must match them; if you change numbers,
  update both.
