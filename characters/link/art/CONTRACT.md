# Link — 3D asset contract (art agent ⇄ gameplay agent)

This file is the single source of truth for every asset the gameplay code expects. Clip names are
**engine keys**: the gameplay code and `characters/link/character.json` refer to them by name.
Change a name, frame count or timing mark only by updating this file *and* telling the gameplay agent.

## 1. Ownership

| Owner | Paths |
|---|---|
| Art agent | `characters/link/art/**` (Python pipeline, `link.blend`, this contract's art notes, `README.md`), `characters/link/sprites/**`, `characters/link/props/**`, `characters/link/icons/**`, `characters/link/portrait.png`, `characters/link/sprite.json` |
| Gameplay agent | everything else, including `characters/link/character.json`, `characters/link/TEST.md`, `characters/link/sfx/**`, all `scripts/**` |

- Never edit files you don't own. Never run `git commit`, `git checkout`, `git stash` or `git reset` (the gameplay agent commits).
- Every file directly inside `characters/link/` and its sub-folders with extension
  json/png/jpg/jpeg/webp/svg/bmp/wav/ogg/txt is **shipped to every player who joins a hosted game** (max 8 MB per file).
  Python, `.blend` and `.md` files are not shipped. Folders whose names start with `.` are skipped.
  **Never put renders, previews or scratch PNGs inside `characters/link/`** except the final deliverables listed here.
  Use `%TEMP%\link_render\` for renders and the preview folder given in your brief for review images.
- `characters/` contains a `.gdignore`, so Godot never imports these files; no `.import` files are created.

## 2. Character brief

Original 3D model built entirely by Python for **Blender 4.5** (`C:\Program Files\Blender Foundation\Blender 4.5\blender.exe`),
in the style and pipeline of `characters/clorinde/art/` (procedural mesh, armature, IK pose solver, secondary motion,
toon shading with inverted-hull outline). No downloaded, ripped or traced game models, textures or images.

**Link, the Hero of Hyrule — classic look**
- Youthful hero, slim athletic build, about 1.65 m tall at Clorinde's scale (he should read slightly shorter than her).
- **Green tunic** (mid green, darker green trim) belted at the waist, light cream **undershirt** sleeves and leggings,
  brown leather **belt** with a round buckle and a pouch, brown **gauntlets**, knee-high brown **boots**.
- **Long green cap** whose tip falls behind his head to the upper back (a soft chain: it must sway and trail on turns and swings).
- Blond hair with side bangs framing the face, **long pointed ears**, blue eyes (big readable shapes; this is shown small).
- **Left-handed**: the **Master Sword** is always in his **left** hand (winged blue-violet crossguard with a yellow gem, violet grip,
  long silver blade). The **Hylian Shield** is on his **right** forearm (blue face, silver rim, red bird crest and a silver triangle emblem above it).
- **Sheikah Slate** (dark slate tablet with a glowing blue eye glyph) clipped to the right hip; it is raised in the right hand for
  Cryonis, Stasis, Bomb and Detonate.
- Gadget props held when used: Sheikah remote bomb (round, dark with glowing blue lines), wooden boomerang (classic shape with a red gem),
  **hookshot** (metal arm-mounted launcher with a claw head and chain), glass **bottle** with a cork, **Bow of Light** (golden, glowing,
  materializes during `enter@bow`, held in the **right** hand, string drawn with the left), **ocarina** (blue) for the recall.
- Silhouette priorities at gameplay zoom (he is ~120-130 px tall on screen): cap tip, pointed ears, sword blade, round shield, green tunic.
  Prefer large shapes and clear value contrast over small detail. The front and back must be easy to tell apart.
- Materials: flat toon ramp (2-3 bands), no image textures that would be missing on another machine; emissive only for the Slate glyph,
  bomb lines, Bow of Light and the Master Sword's faint edge glint.

Rig: name bones like Clorinde's (`root`, `hips`, `spine`, `chest`, `neck`, `head`, `shoulder.L/R`, `upper_arm.L/R`, `forearm.L/R`,
`hand.L/R`, `thigh.L/R`, `shin.L/R`, `foot.L/R`) plus secondary chains `cap.0..n`, `skirt_f/b/l/r`, `hair_l/r`, and prop
sockets `sword` (left hand), `shield` (right forearm), `item.R` (right hand). Save the rigged model with **every clip as a
named Blender Action** in `characters/link/art/link.blend` (the deliverable the user asked for).

## 3. Render and sheet format (same as Clorinde, so all champions share one scale)

- Orthographic camera, tilted 48° from straight down (≈ 42° above the ground), same camera and lighting as
  `characters/clorinde/art/clorinde_render.py`, transparent RGBA, Standard view transform, Eevee.
  *Art note (checkpoint A feedback):* Link is rendered at **82.13 px per metre** (Clorinde's 74.667 × 1.1) so he reads
  ~120 px feet-to-cap; render cells are 384×384 px; `sprite.json` `scale` stays 1.0.
- 8 directions per clip. **Row 0 faces screen-right, then clockwise**: down-right, down, down-left, left, up-left, up, up-right
  (Clorinde turns the rig by −45° per row). No mirroring: Link is left-handed in every direction.
- Packing exactly like `clorinde_sheets.py`: one WebP per clip, columns = frames, rows = the 8 directions, cropped to the clip's
  union alpha box + 2 px, `anchor` = feet position in the cell, `quality=78, alpha_quality=65, method=6`.
- `characters/link/sprite.json` is the full sprite block (the same object Clorinde has under `"sprite"`):
  `{"directions": 8, "scale": 1.0, "offset": [0, 49], "top": <from idle>, "blend": 0.1, "filter": "linear", "shadow": false, "animations": {...}}`.
  Variants of one clip become a list (e.g. `"attack": [a, b, c]`, `"fidget": [a, b, c]`), in the order given below.
- `speed` on `walk` / `run` / `run@*` clips = the world speed (units/s) the cycle was animated for (computed from stride like Clorinde).
- Budgets: each sheet ≤ 4 MB (hard engine limit 8 MB), all of `characters/link/` ≤ 40 MB. Prefer fewer frames at a well-chosen fps
  over many near-identical frames.

## 4. Timing rules (how the engine plays clips)

- `hit` = the frame where the gameplay effect happens (contact, release, launch). Frames **before** `hit` are stretched to the
  ability's windup (listed below), so they must be the anticipation; the `hit` frame itself is the strongest contact pose.
  Frames after `hit` play at the clip's `fps` (follow-through, recovery) and are cancelled if the player starts walking.
- `land`: for clips that carry a movement (dash, jump), frames from `hit` to `land` are stretched over the movement time.
  `land` must be the touch-down frame; frames after it are the landing recovery.
- Loops (`idle`, `walk`, `run`, `*@set` idles/runs, `stun`, `recall`) must loop seamlessly. `loop_from` = first frame of the loop
  part (frames before it play once as an intro).
- `enter@X` plays once when the animation set X starts; `exit@X` plays once when it ends without another action.
  `idle@X` / `run@X` replace idle/run while the set is active.
- Responsiveness beats elaborate motion: the gameplay never waits for an animation. Keep anticipation short and readable,
  make contact frames unmistakable, and put the personality into follow-through and secondary motion.

## 5. Clip list

Frames@fps are targets (±2 frames is fine if it improves the motion; update this table and sprite.json together).
Windup = gameplay seconds the frames before `hit` are stretched to (0 = instant: they play at the clip fps).

### Locomotion and idle
| Clip | Frames@fps | Marks | Notes |
|---|---|---|---|
| `idle` | 24@12 | loop | Combat-ready: sword low in the left hand, shield up on the right arm, weight shifting, breathing, cap and tunic sway |
| `fidget` (list of 3) | 30@15 each | — | (a) twirls the sword and checks the edge, (b) glances at the Sheikah Slate, (c) tugs the cap / rolls the shoulder |
| `walk` | 16@24 | loop, speed≈200 | Slowed walk, shield forward (*fps 16 → 24 so the stride matches 200 units/s*) |
| `run` | 12@20 | loop, speed from stride (≈340) | Athletic run, sword trailing low, cap streaming behind |
| `run_start` | 5@24 | — | Push-off lean into the run (plays over real movement; no delay) |
| `run_stop` | 7@24 | — | Plant, slide a little, settle back into the idle stance (ends exactly on idle frame 0) |
| `turn` | 5@24 | — | Pivot on the lead foot into the new facing (rendered in the new direction) |

### Basic attacks (alternate in order; windup = attack windup, scales with attack speed)
| Clip | Frames@fps | Marks | Notes |
|---|---|---|---|
| `attack` [0] | 14@24 | hit 5 | Left-to-right horizontal slash |
| `attack` [1] | 14@24 | hit 5 | Backhand return slash |
| `attack` [2] | 14@24 | hit 5 | Forward thrust with a step |

### Q — Hero's Blade
| Clip | Frames@fps | Marks | Windup | Notes |
|---|---|---|---|---|
| `q1` | 12@24 | hit 3 | 0.12 s | Quick horizontal slash with a 60-unit step |
| `q2` | 14@24 | hit 4 | 0.15 s | Heavier reverse slash, 90-unit step, weight transfer, cap whips |
| `enter@spin` | 6@24 | — | — | Sword swept back low behind him, deep crouch (charging the spin) |
| `idle@spin` | 12@12 | loop | — | Holding the charge, slight tremble, sword pointing back |
| `run@spin` | 12@20 | loop, speed≈200 | — | Shuffling forward in the charge stance (*fps 14 → 20: stride matches 200 units/s*) |
| `spin` | 14@30 | hit 2 | 0 | Spin Attack: one full 360° turn, sword fully extended, sharp stop |
| `spin_full` | 18@30 | hit 2 | 0 | Great Spin: bigger, faster double spin, lower and wider, heroic finish pose |
| `plunge` | 16@24 | hit 2, land 9 | 0 | Jump Strike: leap, sword reversed point-down, plunge into the ground (frame 9), rise |

### W — Hylian Shield
| Clip | Frames@fps | Marks | Notes |
|---|---|---|---|
| `enter@shield` | 4@30 | — | Shield snaps up in front (must be fully up by frame 3) |
| `idle@shield` | 10@10 | loop | Braced behind the shield, sword ready over it |
| `run@shield` | 12@20 | loop, speed≈220 | Advancing behind the raised shield (*fps 14 → 20: stride matches 220 units/s*) |
| `exit@shield` | 6@24 | — | Shield lowers back to the idle stance |
| `hurt@shield` | 6@24 | — | Blocked hit: shield shoves back, heels slide |
| `parry` | 12@24 | hit 1 | Perfect guard: sharp shield thrust forward, then a confident ready pose |
| `deflect` | 10@24 | hit 1 | Angled shield swipe batting a projectile away to the side |
| `bash` | 12@24 | hit 2 (windup 0.10 s) | Shoulder charge with the shield, short step |

### E — Adventurer's Pouch
| Clip | Frames@fps | Marks | Windup | Notes |
|---|---|---|---|---|
| `bomb_throw` | 14@24 | hit 4 | 0.18 s | Raise the Slate, bomb materializes in the right hand, overhand lob |
| `detonate` | 8@24 | hit 1 | 0 | Quick Slate tap with a flourish |
| `boomerang_throw` | 12@24 | hit 3 | 0.15 s | Sidearm throw (right hand) |
| `boomerang_catch` | 8@24 | — | — | Catches it and twirls it away |
| `hookshot_fire` | 10@24 | hit 3 | 0.12 s | Raise the arm-mounted hookshot, recoil on fire |
| `hookshot_zip` | 14@24 | hit 1, land 10 | (movement) | Yanked off his feet, flying arm-first, lands (frame 10), recovers |
| `cryonis` | 14@24 | hit 5 | 0.20 s | Slate pointed down at the target spot, ice rune pulse pose |
| `stasis` | 12@24 | hit 3 | 0.15 s | Slate held up like a camera toward the target, lock-on snap |
| `fairy` | 24@20 | hit 3 | 0.10 s | Uncorks the bottle (fairy is a separate prop), relieved stretch, back to ready |
| `bomb_launch` | 18@24 | hit 2, land 13 | (movement) | Blasted upward, tuck/flip through the air, three-point landing (frame 13), recover. Also used for the hookshot+bomb vault |

### R — Light Arrow
| Clip | Frames@fps | Marks | Notes |
|---|---|---|---|
| `enter@bow` | 10@24 | — | Bow of Light materializes in the right hand, arrow nocked, draw begins |
| `idle@bow` | 12@12 | loop | Full draw, string tension, slight tremble |
| `run@bow` | 12@20 | loop, speed≈200 | Stepping forward at full draw (*fps 14 → 20: stride matches 200 units/s*) |
| `bow_fire` | 14@24 | hit 1 (windup 0.05 s) | Release with recoil, bow dissolves, back to ready |
| `exit@bow` | 8@24 | — | Cancelled: lowers and dissolves the bow |
| `idle@airbow` | 12@12 | loop | Suspended in mid-air at full draw (feet off the ground, body tilted, cap floating): "Aerial Focus" |

### Vantage (standing on an ice pillar; the pillar is a separate prop, the engine lifts the sprite)
| Clip | Frames@fps | Marks | Notes |
|---|---|---|---|
| `enter@perch` | 6@24 | — | Lands in a crouch on top |
| `idle@perch` | 16@10 | loop | Crouched lookout, hand shading the eyes, cap blowing |
| `exit@perch` | 8@24 | — | Hops down |

### Reactions and lifecycle
| Clip | Frames@fps | Marks | Notes |
|---|---|---|---|
| `hurt` | 8@24 | — | Flinch from a big hit |
| `stun` | 16@12 | loop, loop_from 5 | Staggered, dizzy sway |
| `death` | 24@16 | — | Drops to the knees, sword falls, collapses |
| `spawn` | 20@16 | — | Rises from a crouch, draws sword and shield with a flourish |
| `recall` | 24@12 | loop, loop_from 8 | Raises and plays the blue ocarina |

## 6. Props (`characters/link/props/`, single direction, same camera and pixels-per-metre unless noted)

`characters/link/props/props.json` describes them:
`{"bomb": {"sheet": "props/bomb.webp", "frame_width": W, "frame_height": H, "frames": N, "fps": F, "anchor": [x, y]}, ...}`.
`anchor` = the ground contact point for standing objects, the centre for flying ones. Flying props face **screen-right**
(the engine rotates them), drawn top-down-ish as seen from the game camera.

*Art notes (as delivered):*
- No ground shadow is baked into any prop (the engine draws its own); same 82.13 px/m and camera tilt as Link.
- `pillar_rise` / `pillar` / `pillar_break`: anchor = centre of the 110×110 footprint on the ground. The top face
  centre is **95 px above it** (= `LinkPillar.HEIGHT`); props.json also gives it as `"top": [x, y]` (frame px).
  Link's feet are drawn 49 px below his unit position (sprite `offset` [0, 49]), so for his feet to land on the top
  face while perched his lift must be 95 + 49 = **144** (or draw the pillar prop 49 px lower and keep the lift at 95).
- `light_arrow`: the anchor is 26 px behind the tip (the bright head), the streak trails behind (like the stand-in).
- `boomerang`: seen from straight above, anchor = its centre of mass (the spin pivot).
- `hook_head`: anchor = the back of the collar where the chain attaches. `chain`: one link, anchor = centre.

| Prop | Frames@fps | Notes |
|---|---|---|
| `bomb` | 8@12 loop | Sheikah remote bomb resting on the ground, blue lines pulse |
| `boomerang` | 1 | Seen from above, face-right (the engine spins it) |
| `hook_head` | 1 | Hookshot claw head pointing right |
| `chain` | 1 | One chain link pointing right (tiled along the chain) |
| `pillar_rise` | 6@24 | Cryonis ice pillar bursting up from the ground (footprint 110×110 units). *6 frames = LinkPillar.RISE 0.25 s* |
| `pillar` | 8@8 loop | Standing pillar with a subtle shimmer |
| `pillar_break` | 10@24 | Shattering into chunks |
| `shard` | 1 | Ice shard projectile pointing right |
| `fairy` | 8@16 loop | Pink glowing fairy with wings, seen at gameplay scale (≈ 24 px) |
| `beam` | 1 | Master Sword beam: bright crescent of light pointing right |
| `light_arrow` | 1 | Arrow of light pointing right, long streak shape |

## 7. Icons and portrait

- `characters/link/icons/*.png`, 128×128, RGBA, readable at 48 px: `passive` (Master Sword with glow), `q1`, `q2`, `q3`, `w`,
  `w_bash`, `e_bomb`, `e_detonate`, `e_boomerang`, `e_hookshot`, `e_cryonis`, `e_stasis`, `e_fairy`, `r`.
  Rendered from the real model/props with simple dramatic lighting over a dark rounded-square background, consistent style.
- `characters/link/portrait.png`: 128×128 bust over a dark green radial gradient (like Clorinde's `make_portrait`).

## 8. Checkpoints

- **A** — model + rig turnaround (8 directions) and `idle`, `run`, `q1` rendered in all directions; preview contact sheets.
  Stop and report so the gameplay agent can review.
- **B** — locomotion, attacks, Q and W clips packed, `sprite.json` written, loads in-game without content errors.
- **C** — every clip, props + `props.json`, icons, portrait, `link.blend` saved with all Actions, art `README.md` with commands.
- **D** — fixes from playtest feedback.
