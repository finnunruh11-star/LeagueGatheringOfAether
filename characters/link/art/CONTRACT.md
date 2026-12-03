# Link — 3D asset contract (art agent ⇄ gameplay agent) — v2 "feel pass"

This file is the single source of truth for every asset the gameplay code expects. Clip names are
**engine keys**: the gameplay code and `characters/link/character.json` refer to them by name.
Change a name, frame count or timing mark only by updating this file *and* telling the gameplay agent.

**v2** is the feel pass after the first playtest. Everything marked **(v2)** is new or changed; the
rest of v1 still holds. v1 is archived outside the repo; you don't need it.

## 0. Why v2 exists (playtest feedback)

The player said Link feels rigid and clunky:
- "The whole body should move when running, as well as most other animations." Motion is too small to read
  at game size (he is ~110-120 px tall and the camera usually shows him at 80%).
- "The swings need more oomph." Anticipation is too short and the hit poses don't land with weight.
- "The items don't have natural animations. Link should actually wind up for a throw, then actually throw it,
  as well as catching it in the end."
- The slash effects were longer than the blade. The gameplay side now removes them and shortens the
  attack range: **the blade itself has to sell every hit**, so hit-frame poses must reach out convincingly.
- The shield's drawn hitbox arc is gone: the **shield animation itself** must show the Perfect Parry window.
- Using the bow in mid-air now gets a proper slow-motion "bullet time"; it needs real air clips.

## 1. Ownership

| Owner | Paths |
|---|---|
| Art agent | `characters/link/art/**` (Python pipeline, `link.blend`, this contract's art notes, `README.md`), `characters/link/sprites/**`, `characters/link/props/**`, `characters/link/icons/**`, `characters/link/portrait.png`, `characters/link/sprite.json`, **(v2)** `characters/link/sockets.json` |
| Gameplay agent | everything else, including `characters/link/character.json`, `characters/link/TEST.md`, `characters/link/sfx/**`, all `scripts/**` |

- Never edit files you don't own. Never run `git commit`, `git checkout`, `git stash` or `git reset` (the gameplay agent commits).
- Every file inside `characters/link/` and its sub-folders with extension json/png/jpg/jpeg/webp/svg/bmp/wav/ogg/txt
  is **shipped to every player who joins a hosted game** (max 8 MB per file). Python, `.blend` and `.md` files are
  not shipped. Folders whose names start with `.` are skipped.
  **Never put renders, previews or scratch PNGs inside `characters/link/`** except the final deliverables listed here.
  Use `%TEMP%\link_render\` for renders and the preview folder given in your brief for review images.
- `characters/` contains a `.gdignore`, so Godot never imports these files; no `.import` files are created.
- **(v2)** Until checkpoint D3, don't overwrite `characters/link/sprites/*.webp` with partial work: the game must keep
  running on a consistent set of sheets. Only D0 edits `sprite.json` / `sockets.json` in place (see §11).

## 2. Character brief (unchanged)

Original 3D model built entirely by Python for **Blender 4.5** (`C:\Program Files\Blender Foundation\Blender 4.5\blender.exe`),
procedural mesh, armature, IK pose solver, secondary motion, toon shading with inverted-hull outline. No downloaded,
ripped or traced game models, textures or images.

**Link, the Hero of Hyrule — classic look**: green tunic and long green cap (tip falls behind to the upper back and must
sway), cream undershirt and leggings, brown belt with round buckle and pouch, brown gauntlets and knee boots, blond hair with
side bangs, long pointed ears, blue eyes. **Left-handed**: Master Sword always in the **left** hand, Hylian Shield on the
**right** forearm. Sheikah Slate clipped to the right hip, raised in the right hand for Cryonis, Stasis, Bomb and Detonate.
Gadget props in the right hand. Bow of Light held in the **right** hand, string drawn with the left. Blue ocarina for recall.
Silhouette priorities: cap tip, ears, blade, round shield, green tunic. Flat toon ramp (2-3 bands); emissive only for the
Slate glyph, bomb lines, Bow of Light, the sword's faint edge glint and **(v2)** the shield's parry glint.

Rig: `root`, `hips`, `spine`, `chest`, `neck`, `head`, `shoulder.L/R`, `upper_arm.L/R`, `forearm.L/R`, `hand.L/R`,
`thigh.L/R`, `shin.L/R`, `foot.L/R`, chains `cap.*`, `skirt_*`, `hair_*`, sockets `sword`, `shield`, `item.R`, plus
**(v2)** spring parts (§5.4). Every clip is a named Blender Action in `characters/link/art/link.blend`.

## 3. Render and sheet format

Unchanged from v1 (all champions share one scale):
- Orthographic camera tilted 48° from straight down, 82.13 px per metre, 384×384 render cells, transparent RGBA,
  Standard view transform, Eevee, same lights and ground shadow catcher as now.
- 8 directions per clip. **Row 0 faces screen-right, then clockwise**. No mirroring (left-handed in every direction).
- One WebP per clip, columns = frames, rows = the 8 directions, cropped to the clip's union alpha box + 2 px,
  `anchor` = feet position in the cell, `quality=78, alpha_quality=65, method=6`.
- `characters/link/sprite.json` = the full sprite block. Variants of one clip become a list (`"attack": [a, b, c]`).
- `speed` on `walk` / `run` / `run@*` = the world speed (units/s) the cycle was animated for (from the stride).

**(v2) New global keys** that `link_sheets.py` must write into `sprite.json` (next to `directions`, `scale`, ...):

| Key | Value | Meaning in the engine |
|---|---|---|
| `"turn_rate"` | `1440` | degrees/s the shown direction turns toward the facing (steps through the in-between rows instead of snapping) |
| `"blend_out"` | `0.16` | cross-fade (s) when an action is cut short by walking |
| `"sockets"` | `"sockets.json"` | the socket file (§7) |

**(v2) New per-clip keys** (put them in `Clip.extra`; `link_sheets.py` copies `extra` into the clip's entry):

| Key | Example | Meaning |
|---|---|---|
| `"strike"` | `5` | first frame of the fast part of the action (§4). Only on clips with `hit` > 1 that have a wind-up. |
| `"trail"` | `{"from": 3, "to": 9, "fade": 0.12}` | the engine draws a blade trail following `sword_tip`/`sword_base` (§7 `blade` block) over these frames; `fade` = seconds a trail point lives |
| `"move_variant"` | `"boomerang_catch_run"` | play this clip instead when the unit is moving as the action starts |
| `"while_moving"` | `true` | walking doesn't cancel this action clip (upper-body actions over running legs) |

## 4. Timing rules (how the engine plays clips) **(v2)**

- `hit` = the frame where the gameplay effect happens (contact, release, launch). It must be the strongest,
  clearest pose of the clip: the blade fully extended into the target, the item just leaving the hand.
- **`strike` (v2)** splits the pre-hit frames into **anticipation** `[0, strike)` and **swing** `[strike, hit]`.
  The swing frames always play at the clip's native `fps` and end exactly on `hit`. The anticipation frames fill the
  rest of the gameplay windup **eased out**: the coil happens fast, then the pose creeps (holds) until the swing fires.
  So: the anticipation must *reach* its coiled pose (weight back, arm loaded) and frame `strike - 1` must be a pose
  that can be held; the swing must be readable in its 2-4 frames (big arcs, smear-like spacing, no slow-in).
  If the windup is shorter than the swing, everything is compressed linearly (fast attack speeds).
- Clips without `strike` keep the v1 behavior (frames before `hit` stretched linearly over the windup).
- After `hit`, frames play at `fps` (or over the engine's recovery/movement time for attacks and `land` clips).
  **Walking cancels the follow-through** with a 0.16 s cross-fade into the run, so the frames right after `hit`
  carry the weight (overshoot, settle) and the rest is a bonus.
- `land`: for clips that carry a movement (dash, jump), frames from `hit` to `land` are stretched over the movement time.
  `land` is the touch-down frame; frames after it are the landing recovery.
- Loops must loop seamlessly. `loop_from` = first frame of the loop part (frames before it play once as an intro).
- `enter@X` plays once when animation set X starts; `exit@X` once when it ends without another action.
  `idle@X` / `run@X` replace idle/run while set X is active.
- **(v2) `fall`**: shown by the engine whenever Link is lifted into the air without an action playing.
  **`land`** is played by the gameplay code on touch-down after air states that have no landing of their own.
- Every one-shot starts and ends on its set's stance (STANCE / GUARD / CHARGE / DRAW / PERCH, run poses for
  `boomerang_catch_run`) so cross-fades are seamless; feet stay on the anchor at the first and last frame.
- Responsiveness: the gameplay never waits for an animation. The windups below are fixed by gameplay.

### Gameplay windups and reach (what the frames are stretched to)
| Action | Windup (s) | Reach the hit pose must sell (center to center, px) |
|---|---|---|
| Basic attack | 0.37 at base attack speed, 0.25 at 1.0, 0.13 at 2.0 (scales with attack speed) | **190**: the target champion's center is up to 190 px away. The engine leans his whole sprite up to **45 px** toward it (up to 75 px straight up/down) so the blade meets the body. The rest must come from the pose. |
| Q1 / Q2 | 0.12 / 0.15 (0 after a Perfect Parry or mid-air) | ~225 / ~240, including the engine's 60 / 90 px forward step |
| Spin (tap) → Great Spin | 0 (released from the charge stance) | sword's reach at full extension, ~175-190, growing to 130% with the charge (the engine scales the hit area, not the sprite) |
| Bash | 0.10 | ~200 |
| Bomb / Boomerang / Hookshot / Cryonis / Stasis | **0.30 / 0.28 / 0.26 / 0.30 / 0.28** ("cinematic") | — |
| Detonate, Fairy Bottle, bow release | 0 (instant; the clip must not delay the effect) | — |

Screen geometry, so you can judge reach from your renders: the unit position is **49 px above the feet anchor**
(sprite `offset` [0, 49]). A target champion's body spans roughly ±25 px horizontally around its unit position and
from its feet (49 px below its unit position) up ~110 px. Because of the 48° camera tilt, reach toward the camera
(down) or away (up) is foreshortened: favor swings that travel **vertically as well as horizontally** at the hit
(rising or falling diagonals, a slight downward chop), so the tip still reaches in the up/down rows.

## 5. Motion style guide **(v2)**

Exaggerate ~1.3-1.5× beyond realistic: at 80% zoom a 5 cm motion is ~3 px and invisible.

### 5.1 Body mechanics (every clip)
- **Hips lead, extremities follow** (overlap): rotations start in the pelvis, travel up the spine to the chest, then
  the shoulder, elbow, wrist and blade, each 1 frame later. The head stabilizes (counter-rotates a little, eyes on target).
- **Weight is always somewhere**: shift the pelvis over the supporting foot before an action; plant the front foot
  on the swing; the back heel lifts. No action with both feet glued in place.
- **Anticipation ≥ 30%** of the pre-hit frames, in the opposite direction of the action (coil away, drop before a jump).
- **Overshoot 10-20%** past the hit pose, then settle with one small counter-bounce. Cap, hair, skirt and the spring
  parts (§5.4) whip through and lag behind.
- **Arcs, not straight lines**: hands and blade travel on curved paths. Use spacing (few frames, big gaps) in the
  swing and many frames close together in anticipation and settle (ease in/out).
- Bake with smooth interpolation: keys should be Hermite-sampled every frame as now; avoid tension-0 holds unless
  you really want a hold, and add in-between keys where a pose snaps.

### 5.2 Locomotion targets (in px at 82.13 px/m)
- **Run** (12@20): pelvis bob **6-8 px** twice per cycle (lowest at contact, highest at push-off/flight); lateral sway
  3-4 px toward the supporting foot; forward lean **12-18°**; hips twist ±12° and chest counter-twist ±20°;
  arm pump ±50° with elbows bent ~90° (the sword trails low and back in the left hand, the shield arm pumps);
  head bob damped to half the pelvis bob; clear contact / down / passing / up poses with a real flight phase;
  cap streams back and bounces; skirt flares on each stride; scabbard and pouch bounce (§5.4).
- **Walk** (16@24, slowed, shield forward): pelvis bob 4-5 px, heel-toe roll, smaller arm swing.
- **Idle** (24@12): breathing the chest rises 2 px; weight shifts from foot to foot over the loop (pelvis 3-4 px);
  sword hand turns the blade a little; cap and hair sway.
- **run_start / run_stop / turn**: more frames (table), strong lean into the start, overshoot on the stop.

### 5.3 Actions
- Sword swings: shoulder and hip drive the swing; the front foot steps toward the target on the swing; the blade
  is **fully extended toward the target on `hit`** (tip far from the body, see §4); a strong follow-through wrap.
- Throws (bomb, boomerang): load = step back, weight on the rear foot, throwing arm cocked, the item **visible in
  the hand from frame 0**; swing = step in, hips then chest then arm whip, wrist snap; release on `hit` with the arm
  extended along the throw; follow-through onto the front foot, the free arm swings back for balance.
- Catch: reach toward the incoming item before the catch frame, absorb (elbow bends, shoulder dips) on contact.
- Slate actions (Cryonis, Stasis, Detonate, bomb spawn): the Slate is raised with intent, framed, then a decisive
  thrust/snap with a small recoil; weight moves with it.
- Shield: braced stance, knees bent, weight low and forward; impacts shove him back with heel slides.
- Air: loose limbs, cloth floating; landings absorb deep (knees, hips, hands) and recover.

### 5.4 Secondary motion **(v2)**
Keep the simulated cap, skirt and side locks. Add spring-driven secondary motion (lag + overshoot, settles in 0.2-0.4 s)
for: the **scabbard** (and the sword when it is stowed on his back), the **shield when slung on his back**, the
**belt pouch**, the **Sheikah Slate on the hip** and a **belt flap/tassel** if the model has one (add a small one if not).
Short Verlet chains like the cap (or angular springs on single bones) are fine. They must loop cleanly in loops (the bake
already runs loops three times).

## 6. Clip list **(v2)**

Frames@fps are targets (±2 frames is fine if it improves the motion; keep this table and `sprite.json` in sync).
Clips not listed keep their v1 spec (fidgets, perch set, stun, death, spawn, recall); polish them only if budget allows.

### Locomotion, idle, air
| Clip | Frames@fps | Marks | Notes |
|---|---|---|---|
| `idle` | 24@12 | loop | §5.2 |
| `walk` | 16@24 | loop, speed≈200 | §5.2 |
| `run` | 12@20 | loop, speed from stride (≈340) | §5.2 — the most visible clip in the game |
| `run_start` | 8@30 | — | drop and push off into the first stride; ends on `run` frame 0 |
| `run_stop` | 10@30 | — | plant, heels skid, upper body overshoots forward, settles on `idle` frame 0 |
| `turn` | 8@30 | — | pivot on the lead foot, upper body leads, cap swings wide (rendered facing the new direction). Played for **clockwise** turns on screen (right -> down -> left): starts 150° to his left |
| `turn_ccw` **(new)** | 8@30 | — | `turn` mirrored for counter-clockwise turns on screen: starts 150° to his right, pivots on the left foot; ends on `run` frame 0 like `turn` (the engine falls back to `turn` if missing) |
| `fall` **(new)** | 8@15 | loop | airborne: limbs loose and slightly spread, cap/tunic streaming upward. No baked shadow |
| `land` **(new)** | 12@30 | land 1 | frame 0 airborne (= `fall` frame 0), contact on 1, deep absorb 2-3, rise, settle on `idle` frame 0; shadow from frame 1 |

### Basic attacks (alternate in order)
| Clip | Frames@fps | Marks | Notes |
|---|---|---|---|
| `attack` [0] | 18@30 | strike 5, hit 8 | horizontal slash (left to right of the screen-facing swing, as now) |
| `attack` [1] | 18@30 | strike 5, hit 8 | backhand return slash |
| `attack` [2] | 18@30 | strike 5, hit 8 | forward thrust with a step |
No `trail` key on attacks (the player asked for no trail on basic attacks), but export their `blade` block (§7).

### Q — Hero's Blade
| Clip | Frames@fps | Marks | Notes |
|---|---|---|---|
| `q1` | 16@30 | strike 3, hit 5, trail 3-9 (fade 0.12) | quick horizontal slash, step forward (the engine slides him 60 px) |
| `q2` | 18@30 | strike 4, hit 7, trail 4-11 (fade 0.12) | heavier reverse slash, big weight transfer (engine slides 90 px), cap whips |
| `enter@spin` | 8@30 | — | sword swept back low behind him, deep crouch (charge starts) |
| `idle@spin` | 16@15 | loop | holding the charge: coiled, breathing hard, blade low behind, slight tremble |
| `run@spin` | 12@20 | loop, speed≈204 | shuffling forward in the charge stance |
| `spin` | 20@30 | hit 2, land 13, trail 1-14 (fade 0.22) | **(v2) fuller and twirlier**: at least 1¼ turns (450°), wide low stance, both arms extended, blade level and at full reach, cap/skirt/tunic flare out, a crisp stop and settle. `land` = the end of the sweep (frames hit..land play at native fps, walking can't cut them) |
| `spin_full` | **28@30** | hit 2, land 20, trail 1-20 (fade 0.28) | Great Spin: 2 full turns, a small hop on the second, even lower and wider, heroic finish (+2 frames for the finish). `land` as for `spin` |
| `plunge` | 20@30 | hit 3, land 11, trail 3-11 (fade 0.15) | Jump Strike: leap, sword reversed point-down, plunge into the ground on `land`, rise |

### W — Hylian Shield
| Clip | Frames@fps | Marks | Notes |
|---|---|---|---|
| `enter@shield` | **9@30** | — | **(v2)** the shield snaps up with a brace step and is fully up by frame 2; a **bright metallic glint sweeps across the shield face on frames 2-8** (the 0.3 s Perfect Parry window); no glint on frame 8. Must read at game size (the shield is ~20 px) |
| `idle@shield` | 12@12 | loop | braced, low and forward, breathing; no glint |
| `run@shield` | 12@20 | loop, speed≈220 | advancing behind the raised shield |
| `exit@shield` | 8@30 | — | shield lowers back to the stance |
| `hurt@shield` | 8@30 | — | blocked hit: shield shoves back, heels slide, back to braced |
| `parry` | 14@30 | hit 1 | sharp shield thrust with a small hop-step, then a confident ready pose |
| `deflect` | 12@30 | hit 1 | angled swipe batting a projectile aside |
| `bash` | 14@30 | strike 2, hit 4 | shoulder charge with the shield, short step |

### E — Adventurer's Pouch
| Clip | Frames@fps | Marks | Notes |
|---|---|---|---|
| `bomb_throw` | 24@30 | strike 6, hit 9 | §5.3 throw. Frame 0 the bomb is already glowing in his right hand (Slate tapped at the hip). Load: step back, arm cocked high. Release overhand above shoulder height on 9 |
| `detonate` | 10@30 | hit 1 | Slate tap with a flourish (instant) |
| `boomerang_throw` | 20@30 | strike 5, hit 8 | §5.3 sidearm throw: torso coils away, arm back at hip height, step in, whip, release on 8 with the arm extended at chest height, wrist flick |
| `boomerang_catch` | 12@30 | hit 4 | the engine starts it so that frame 4 lands exactly when the boomerang arrives, and turns him toward it. 0-3 the right arm reaches forward and up, palm open; 4 catch (the boomerang appears in the hand on 4); 5-9 absorb + twirl; hidden at the belt from 10. Extra: `"move_variant": "boomerang_catch_run"` |
| `boomerang_catch_run` **(new)** | 12@30 | hit 4 | the same catch over running legs (a run stride at ≈340 speed), starts and ends in run poses, the catch arm reaches out front. Extra: `"while_moving": true` |
| `hookshot_fire` | 18@30 | strike 4, hit 7 | brace wide, left hand supports the right forearm, aim; fire on 7 with strong recoil (arm kicks up, chest rocks back, back foot slides); hold the aim, then lower |
| `hookshot_zip` | 18@30 | hit 1, land 13 | yanked forward off his feet, flying arm-first with the legs trailing; touch-down crouch on 13; recover |
| `cryonis` | 22@30 | strike 5, hit 9 | raise the Slate toward the spot, lean back (charge), thrust it down-forward on the swing, pulse on 9; recover |
| `stasis` | 20@30 | strike 5, hit 8 | Slate raised like a camera at eye level, framing; lock-on snap on 8 (wrist flick, small recoil); recover |
| `fairy` | 18@30 | hit 1 | uncork on frame 1 (instant gameplay), relieved stretch, back to stance. The fairy is drawn by the engine (spiraling around him), not in the sprite |
| `bomb_launch` | 24@30 | hit 2, land 17 | blasted upward, tuck/flip, three-point landing on 17, recover. Also used for the hookshot+bomb vault |

### R — Light Arrow
| Clip | Frames@fps | Marks | Notes |
|---|---|---|---|
| `enter@bow` | 12@30 | — | Bow of Light materializes in the right hand, arrow nocked, full draw by 11 |
| `idle@bow` | 12@12 | loop | full draw, string tension, slight tremble, breathing |
| `run@bow` | 12@20 | loop, speed≈204 | stepping forward at full draw |
| `bow_fire` | 16@30 | hit 1 | release with a strong recoil (bow arm kicks, string hand flies back), bow dissolves on 6-10, back to stance |
| `exit@bow` | 10@30 | — | lowers and dissolves the bow |
| `enter@airbow` **(new)** | 10@30 | — | from a mid-leap pose into the drawn bow in mid-air (the bow materializes fast) |
| `idle@airbow` | **16@12** | loop | **(v2)** slow-motion float at full draw: cloth and hair drift slowly upward, body sways gently, feet off the ground. No baked shadow |
| `bow_fire_air` **(new)** | 16@30 | hit 1 | release recoil pushes him back and a little up, bow dissolves, sword and shield come back, ends exactly on `fall` frame 0. No baked shadow. Extra: `"while_moving": true` |

### Reactions and lifecycle
| Clip | Frames@fps | Marks | Notes |
|---|---|---|---|
| `hurt` | 10@30 | — | flinch from a big hit, recoil and settle |
| `stun`, `death`, `spawn`, `recall` | as v1 | as v1 | polish only if budget allows |

## 7. Sockets — `characters/link/sockets.json` **(v2)**

2D positions of key points on Link for every rendered frame, so the engine can start projectiles from the hand,
draw blade trails along the real blade, lean the sprite exactly as far as the blade needs, and put sparkles on the tip.

**Computed from the bake, not from renders**: for every clip, direction and frame, take the same solved pose that is
rendered, compute each point in world space (rig rotated for the direction, like `set_direction`), and project it with
the render camera (`world_to_camera_view`), exactly like `anchor_px`.

```json
{
 "version": 1,
 "names": ["sword_tip", "sword_base", "hand_sword", "hand_item", "item_tip", "shield", "bow", "head", "chest"],
 "clips": {
  "idle": {"frames": 24, "d": [[x, y, z, x, y, z, ...], "... 8 arrays, one per direction (sheet row order)"]},
  "q1":   {"frames": 16, "d": ["..."],
           "blade": {"sub": 4, "from": 3, "to": 9, "d": [[tx, ty, tz, bx, by, bz, ...], "... 8 arrays"]}}
 }
}
```

- **Keys** of `clips` are exactly the sprite.json animation keys, list variants as `name#1`, `name#2` (e.g. `attack`,
  `attack#1`, `attack#2`). Every clip in `sprite.json` must be present, with `frames` equal to its frame count.
- `d[dir]` is a flat int array: for frame `f` and name index `n`, values `[(f * N + n) * 3 + 0..2]` (N = number of names).
- **Units and axes**: sprite pixels at scale 1, **relative to the clip's anchor** (the feet point = world origin
  projected), `+x` screen-right, `+y` screen-down (image rows), `z` = depth toward the camera in pixels relative to the
  origin (`+` = in front of the origin, nearer the camera). Round to integers.
- **Names** (always present, even when the item isn't shown — then use the natural fallback):
  `sword_tip` = point of the Master Sword's blade (wherever the sword is: hand, back, dropped);
  `sword_base` = the blade's base just above the crossguard; `hand_sword` = left grip centre;
  `hand_item` = right grip/palm centre (bomb, boomerang, Slate, bottle are held here);
  `item_tip` = the functional point of the shown right-hand item (hookshot muzzle/claw, Slate screen centre, bottle mouth,
  boomerang centre, bomb centre); `hand_item` when nothing is held;
  `shield` = centre of the shield's face (on the arm or on the back); `bow` = the nocked arrow's tip when an arrow is
  shown, else the bow's grip, else `hand_item` — **(v2)** except on the release (`hit`) frame of `bow_fire` /
  `bow_fire_air`, where it is the arrow tip of the frame before (the Light Arrow starts there);
  `head` = centre of the head; `chest` = sternum.
- **`blade`** block (dense blade path for trails and sweep timing): required on every clip with a `trail` key and on the
  three `attack` clips. `sub` samples per frame between `from` and `to` (inclusive): sample `i` is at frame time
  `from + i / sub`, `i = 0 .. (to - from) * sub`; each sample is `[tip x, y, z, base x, y, z]`. Sample the pose with
  `clip.pose_at(t)` + the solver at fractional times (the cloth simulation is not needed for the sword).
  Its `from`/`to` must cover the `trail` range.
- Size budget: `sockets.json` ≤ 1.5 MB. Write it compactly (no indentation inside the arrays).
- **Validation image** (in the preview folder, not the repo): for a few clips and directions, draw the sockets
  (colored dots) and the blade path over the rendered frames, to prove they line up with the pixels.

## 8. Props (unchanged)

`characters/link/props/` + `props.json` as delivered in v1 (`bomb`, `boomerang`, `hook_head`, `chain`, `pillar_rise`,
`pillar`, `pillar_break`, `shard`, `fairy`, `beam`, `light_arrow`; anchors and the pillar `top` as now).

## 9. Icons and portrait (unchanged)

`characters/link/icons/*.png` (14 icons, 128×128) and `characters/link/portrait.png` as delivered in v1.

## 10. Budgets **(v2)**

- Everything **shipped** from `characters/link/` (json/png/webp/... as listed in §1) ≤ **25 MB** (it is ~16.4 MB now).
  Online lobbies currently fail to transfer character packs above ~32 MB, so this is a hard limit.
- Each sheet ≤ 4 MB. If the total gets tight, trim frames from low-value clips (fidgets, death, spawn, recall, perch)
  before touching attacks, Q, throws, the run or the shield set.

## 11. Checkpoints **(v2)**

Review images go to the preview folder from your brief (PNG contact sheets with frame numbers, plus GIFs).
Stop and report at each checkpoint; wait for the gameplay agent's go.

- **D0 — sockets for the current clips (fast, no re-authoring).** Add a `sockets` command (bake only, no rendering) and
  write `characters/link/sockets.json` for the clips **as they are now** (it must match the current sheets exactly). Edit
  the current `sprite.json` in place (don't repack): add the global keys of §3 and `strike` marks on the current clips
  that have a wind-up (your best frame by eye), `trail` keys on `q1`, `q2`, `spin`, `spin_full`, `plunge`. Update
  `link_sheets.py` so future packs write all of these. Report the hit-frame `sword_tip` offsets (§7 units) per direction
  for `attack` ×3, `q1`, `q2`, and the max tip distance from the unit position `(0, -49)` per direction over `spin`'s trail.
- **D1 — rig + locomotion + sword.** Spring parts (§5.4), `idle`, `walk`, `run`, `run_start`, `run_stop`, `turn`,
  `attack` ×3, `q1`, `q2`, `enter@spin`, `idle@spin`, `run@spin`, `spin`, `spin_full`, `plunge`: previews in 3 directions
  (1 down-right, 2 down, 4 left), contact sheets + GIFs.
- **D2 — shield, gadgets, bow, air.** The shield set (with the parry glint), every E clip including both catches,
  the bow set, `enter@airbow`, `idle@airbow`, `bow_fire_air`, `fall`, `land`, `hurt`: previews as in D1.
- **D3 — final.** Every clip rendered in 8 directions, sheets packed, `sprite.json` (v2 keys and marks) and
  `sockets.json` regenerated, `link.blend` saved with every Action, art `README.md` updated, size report.
