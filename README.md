# CusOba - Custom MOBA Sandbox

A small top-down MOBA for playing with friends, built around **custom characters**:
drop a folder with a JSON file (and optional sprites) into `characters/` and it's playable.

The finished custom packs from
[CusOba-Characters](https://github.com/finnunruh11-star/CusOba-Characters) require the
matching gameplay kits included in this game version. Updating only their character
folders in an older game is not enough: pull this game too, then run **Play.bat**.
Keep each pack directly under `characters/` (for example `characters/margulon/character.json`).
**Play.bat installs the matching finished custom packs automatically.**
Clorinde, Fih, Sion, and Yareli are bundled with this game.
Both players only need to pull this same game version and run it.
The first launch after a pack update needs internet; subsequent launches work offline.
Archive extraction supports older Windows .NET Framework installations, without
requiring a PowerShell upgrade.
Existing versions of replaced packs are preserved under `.godot/character-backups/`;
other packs are untouched. Publish the matching character-repository revision before
publishing this game update, so the first-launch download is available.
With the packs installed, the focused integration check is
`godot --headless --path . res://tests/custom_character_support.tscn`.

Godot 4.7 (tested with 4.7.1), GDScript, Compatibility renderer.

### Local fixes in progress
- Rune feedback includes the historical keystones, PTA stack/exposure markers,
  screen-readable stack badges and Conqueror's actual five-stack buff window,
  Bone Plating's three consumable plates, and Demolish's tower charge, ready marker
  and correctly targeted empowered-hit burst. Damage procs, shields and movement
  keystones have dedicated procedural effects; passive/stat and utility choices use
  their HUD, status, ward or selection feedback rather than invented explosions.
  Visuals are original, League-inspired rendering, not identical official assets.
- Ghost has cyan motion trails and haste chevrons; Ignite has orange/red flames,
  Exhaust an hourglass, and Heal/Barrier clearer healing/shield cues. Persistent
  spell labels keep their screen size when zooming out and follow replicated
  status lifetimes and unit visibility.
- Match loading shows player/champion names, both summoner spells and all nine
  selected runes/shards with hover descriptions. Large team rows scroll horizontally;
  previews still leave gameplay sheets deferred until selected-match preparation.
  **Tab** retains KDA, CS, items, summoners and mute controls, adds all selected runes
  with detailed hover text, and scrolls vertically with the mouse wheel.
- Sion retains the artwork and sheet dimensions from CusOba-Characters. His native
  kit uses the reviewed Scion patch-12.8 timing, Q cone, W radius, E hitbox, R
  steering/leap, zombie decay and action locks. Contact-frame metadata is adapted
  to his existing sheets; the shared installer must not replace this bundled pack.
- Bot configuration is lane/position plus Brick, Normal or Scripting intelligence;
  personality presets and their command-line overrides are removed.
- Champion select now has portrait-based team cards, highlighted picks and explicit
  **Lock in**. Everyone locks in before the host starts. Random-card maps retain their draft.
- **Runes** opens primary/secondary path icons and selectable rows, with selected-state
  highlighting and all current/historical choices, including all five Hunter runes.
  Hover for a summary; hold **Shift** for detailed values and patch information.
  Rune panels scroll independently; the three stat-shard rows remain visible.
- Every loaded champion has at least **three rune pages and three six-item builds**.
  Class-specific plans cover bruisers, marksmen, mages, assassins, tanks and supports;
  authored champion builds remain available (including Link's AD/AP and Sion's siege).
  Save named rune pages in the picker; save and switch item builds in the shop's
  **Preset** row. Switching changes the shopping plan, never your owned inventory.
  Bots choose a legal rune page and a full preset plan, with their normal lane/jungle starters.
- The **+** badge on each lobby player opens positive bonuses: damage/gold percentages,
  starting gold and flat stats. Gold/damage bonuses apply once; flat stats survive
  leveling and respawns. Bright gold badges expose changed values to everyone.
  **Only host may edit bonuses** is enforced by the server. There are no balance caps;
  non-finite/negative values and values beyond the numerical safety bound of 10^12 are
  explicitly rejected. Cooldown bonuses are **ability haste**, so +500 is valid.
- Turrets are original hooded, shield-bearing stone guardians with an 88.4-unit
  footprint. Their bases are permanent terrain for movement/pathing, even after destruction.
- **Spiked Bat** (375g): 30 HP, 10 AD, +2.5 AD per stack (10 maximum).
  **Mejai's Fleshraker** (1525g, upgrades Bat): 120 HP, 10 AD, +3 AD per stack
  (25 maximum), +20 lethality at 10 stacks. Bat gains 2/1 stacks for kills/assists and
  loses 5 on death; Fleshraker gains 4/2 and loses 10. Upgrade carries stacks.
  Their AD counter is separate from Dark Seal/Mejai's AP Glory; artwork is original
  reddish-purple bat and spiked-rake rendering.
- Rift keeps **11.24 economy**, with **14.10-inspired objective mechanics**:
  elemental Soul effects, Baron-enhanced minions, rideable summoned Herald and
  Void Grub siege stacks. No elemental map transformations are added.
- All active status effects have an authored or fallback icon, stack count and
  hover description above unit bars and beneath inspected-unit stats. Hidden combat
  buffs and permanent objectives are included; visible non-owner status details
  replicate to guests. Right-click inspects units while keeping attack/move behavior;
  right-click an allied Herald to ride it.
- Health/status bars keep their screen size when zooming out, with heavier 1000-HP
  divisions. Minion attack previews fill the actual HP removed, not a lethal threshold.
  Inspection includes a portrait and live HP/mana bars. The bottom HUD shows enemy
  visibility and the gold still needed for the next planned item; **funded** means
  enough gold, not that inventory, location or purchase restrictions are satisfied.
- **Settings** has Display, Accessibility, Gameplay, Camera, Audio and Keys tabs.
  Display offers Windowed, Borderless fullscreen and Exclusive fullscreen, VSync,
  and an FPS limit of Unlimited, 30, 60, 120, 144 or 240. Defaults are windowed,
  VSync on and unlimited FPS. F11/Alt+Enter toggles the last fullscreen mode
  (initially borderless); older fullscreen preferences migrate to borderless.
  Audio separates Master, champion/sound effects, team pings and announcements.
  **Tab** exposes M/X buttons to mute/unmute each player's pings and emotes locally;
  combat sounds remain audible. Bots send rate-limited tactical pings, emote after
  kills and respond to nearby human team pings without adding personality presets.
- Available abilities buffer through the champion's own action/recovery animation;
  long cooldowns are not queued. Melee bot execution preserves committed attacks,
  and cannon minions skip inaccessible allied-turret lane waypoints. Shared bot
  threat lists are cached once per physics frame; historical item processing runs
  only for owned Treeline-exclusive items, without redundant stat rebuilds.
  Three-minute native bot runs were checked; occasional rendering/cold-start
  spikes remain, so this is not a claim that all stutter has been eliminated.
- Affordable item prices are brighter; active items have a gold inset and **A**
  badge. Tiamat/Ravenous cleave circles and Titanic's cone show their gameplay area.
  Positional spell effects require local sight; persistent procedural effects recheck
  fog visibility. Leaving a match while dead immediately clears the grayscale layer.

Focused feature checks:
`godot_console --headless --max-fps 120 --path . res://tests/loadout_features.tscn --quit-after 3600`
and
`godot_console --headless --max-fps 120 --path . res://tests/rift_objectives.tscn --quit-after 3600`.

Focused checks:
`godot_console --headless --path . res://tests/rune_feedback.tscn -- --compact=0`,
`godot_console --headless --path . res://tests/bot_configuration.tscn -- --compact=0`,
and `godot_console --headless --path . -- --auto=practice --map=arena --char=sion --selftest=sion --compact=0`.

### Engine audit: completed work and deliberate limitations

Items marked deferred keep the existing implementation. They were not replaced with
untested shortcuts that could change movement feel, combat timing or smoothness.

| # | Area | Result |
|---|---|---|
| 1 | Fast projectiles | Fixed: swept circle contacts in travel order, piercing/return/reflection preserved, exact wall contacts. Homing basic attacks retain their separate delivery rules. |
| 2 | Unreachable / temporary terrain | Fixed: partial paths stop at a reachable frontier; no forced blocked segment or empty-path direct steering. Active routes notice temporary-wall changes. An order already completed at an unreachable frontier needs a new click after terrain changes. |
| 3 | Last-hit damage | Fixed missing Baron reductions and chance filtering; Dematerializer was already implemented. Existing deterministic items, shields, penetration and empowered attacks remain included. Random outcomes, burns, independent follow-ups and unimplemented custom-kit previews are not guaranteed. |
| 4 | Client movement prediction | Deferred: host-authoritative movement retained. Prediction needs real latency/loss and reconciliation tests before risking rubber-banding. |
| 5 | First-use rendering | Selected roster, minion bodies and common effects/sounds warm behind the loading barrier. This is not exhaustive warming of every future spell/material. |
| 6 | Decode / upload memory | Prospective 512 MB concurrent decode estimate and 2 ms upload scheduling; selected audio preloaded. Oversized single images and driver work cannot be preempted; final VRAM is unchanged. |
| 7 | Full world replication | Deferred: retain the 20 Hz full snapshot format. Delta baselines/resynchronization need real loss tests. |
| 8 | Distant minion previews | Fixed: nearby living human opponents only, with authoritative updates and stale-remote clearing. No unsafe frame cache. |
| 9 | Combat-query indexing | Deferred: linear queries remain. A stale same-frame index could miss units that just moved. |
| 10 | Fog rendering / source cap | Deferred: continuous mask rendering and the GPU source cap remain. A source-selection overhaul needs crowded CPU/GPU visibility comparisons. |
| 11 | HUD / effects churn | Earlier retained minimap terrain and reused status emitters remain. Further HUD dirty-state throttling is deferred rather than delaying live cues. |
| 12 | Cosmetic network priority | Deferred: reliable FX delivery unchanged; channel changes need ordering/loss tests. |
| 13 | Reconnection | Deferred: existing-champion reassignment is not implemented. Needs identity, ownership and disconnect/rejoin coverage. |
| 14 | Callback scheduler | Deferred: no new cancellation/ownership abstraction. Existing callbacks must still guard their own captured entities. |
| 15 | Temporary vision clock | Fixed: sight lifetime follows simulation time, not wall-clock time. |
| 16 | Early custom-content validation | Full formula/schema preflight remains deferred. The network regression did uncover and fix memory-backed sprite hashing, which previously broke approved custom packs. |
| 17 | Strict / network regressions | Added one runner requiring an expected PASS, clean error log and successful exit. Includes a three-process host/guest/late-join content/lobby test; not a latency, combat-replication or reconnection test. |
| 18 | Worst-case performance coverage | Opt-in native profiling separates preparation from gameplay, retaining averages, worst frames and over-budget counts. No brittle shared-machine performance threshold or claim that all stutter is gone. |

Run the current-roster checks in PowerShell:

```powershell
.\tests\run_regressions.ps1
.\tests\run_regressions.ps1 -Native -Fixture match_loading,display_settings
.\tests\run_regressions.ps1 -Network
```

The default suite contains 14 fixtures; the optional network mode launches and cleans up
only its own three processes. Logs default to `.godot/regression-logs`; `-LogDirectory`
selects another folder. Godot can exit zero with script errors, so exit status alone is
never a pass. The absent historical Shadowsniper pack is not covered by the default suite.
Use `-Godot` if the Godot console executable has a different name.

`--perf=15` reports native timing every 15 seconds. Tables before
`match: gameplay timing begins (loading excluded)` include preparation; subsequent
tables measure gameplay. Compare equivalent native rosters/maps, not headless drawing.
The checked five-bot Treeline run had zero over-budget simulation ticks in five
15-second gameplay windows (worst 7.44 ms). Drawing averaged 3.49-4.63 ms; the first
window still had one 64.02 ms frame, while the next four had no frames over 16.7 ms.
Preparation itself still had 16 over-budget frames, including a 91.62 ms worst frame.
These are observations on a shared Windows/NVIDIA machine, not universal guarantees
or a controlled percentage-speedup claim.

## Beginner guides

1. [Add your first character](docs/add-a-character.md)
2. [Get a Blender character model with copy-and-paste prompts](docs/blender-character-prompts.md)
3. [Host or join a game](docs/host-or-join.md)

## Run it
- Double-click **Play.bat** (needs Godot: `winget install GodotEngine.GodotEngine`), or
- Open the folder in Godot 4.7 and press **F5**, or
- `godot --path .` from this folder

After pulling or merging new characters, close the running game and launch **Play.bat**
once, or run `godot --headless --path . --import` before starting it again.
This refreshes Godot's local script-class cache. Errors such as `Identifier "SniffKit"
not declared` followed by missing `has_effect` or `run_command` calls indicate that
new kit scripts have not been registered yet.

Play.bat only runs that preparation pass when a script, an imported image or the Godot build has
changed since the last one (`tools/import_stamp.ps1` takes the fingerprint); otherwise it starts the game
straight away. Whatever is written after it goes to the game: `Play.bat --perf`, `Play.bat --models`.

### Loading
- **Startup** reads character metadata, small icons and previews, not full gameplay sheets, sounds or models.
  A missing portrait uses a champion symbol until its small portrait has been cached after match loading.
  Joining still reads the raw shared files for content verification/transfer; it does not decode their sheets.
- **After champion select**, a dedicated loading screen prepares the chosen map and selected champions,
  including summons, models, effects and item artwork. Each player has a percentage and current stage.
  The host waits for **every connected human, including itself**; bots use the host's loading progress.
  There is no timeout that silently starts an unfinished match. Errors stay visible; the host can return
  everyone to the lobby, or a guest can leave. Disconnected players become bots without blocking the others.
  Cancelling stops pending preparation, and old-match progress cannot release a new match.
  Native clients also draw temporary, non-simulating copies of the selected champions,
  both teams' minion bodies and common effects behind the loading screen. These copies
  never receive entity IDs, enter combat registries or send network events, and are
  removed before readiness. Selected WAV/OGG audio is decoded here too; common
  procedural sound and sprite-fidget randomness is separate from gameplay randomness.
  Headless servers skip GPU warmup. All peers need **protocol 32**.
  Decoding admits the next sheet only when the concurrent decoded-image estimate stays
  within 512 MB; one oversized sheet is allowed alone so it cannot deadlock. Texture
  uploads use a 2 ms per-frame scheduling budget. This does not reduce final texture
  quality or resident VRAM, and one upload/driver compilation can still exceed that budget.
- **Compact character textures** (Settings > Display, on by default): the game keeps a copy of every sheet in
  the graphics card's own compressed format (BPTC). Such a copy takes a quarter of the video memory, loads
  several times faster than the image file and looks a touch softer up close. Existing copies are used
  when a selected sheet is needed; missing copies no longer trigger all-champion compression in the lobby.
  A sheet that has none yet is decoded for the loading screen. Copies live in Godot's user
  folder under `cache/sheets` (delete the folder at any time; it is made again). `Play.bat --compact_now`
  makes all of them in one go, `--compact=0` runs without them.
- **Maps**: how a map's cliffs, trees and ground clutter are laid out is worked out the first time the map is
  played and kept under `cache/map_art` in the user folder; it is made again when the map or the scripts that
  lay it out change. Layout generation runs on a worker; rendering/baking stays on the main thread, behind
  the loading screen. Twisted Treeline uses a colder, darker haunted palette, bare trees, low mist and spirit
  motes without adding downloaded gameplay art.

**Practice** starts an offline lobby: add bots to either team, pick a map, start.
The *Training Arena* map has dummies that show your DPS.

### Fih

Fih is a bundled ranged support with animated water-fish attacks, **-100 percentage
points of critical strike chance**, and **+20% heal and shield power**. Riptail (Q)
deals 500-1500 (+450% AP) magic damage and slows enemies. Lantern Jelly (W) adds
34% of Fih's max HP to its opening heal and 17% to each pulse. Slipstream (E)
combines a short dash with a shield. High Tide (R) extends an active jellyfish's
life and adds 12% of Fih's max HP to the heal on each empowered hit.

Regression check: `godot --headless --path . res://tests/fih.tscn`.
Her sprites were baked from the supplied animated fish GLB with
[`tools/fih_sprites/render.py`](./tools/fih_sprites/render.py).

### Yareli

Yareli, the Surging Gunslinger, is a bundled marksman who fights on the move.

- **Passive - Critical Flow / Merulina Guardian:** 1.5s of real movement gives **10% critical strike
  chance** (it lasts while she keeps moving and 0.5s after she stops). Taking down an enemy that carries
  her Sea Snare gives **20% attack speed for 5s** and heals Merulina by 10-15% of her maximum health.
- **Q - Toxocyst Overdrive:** basic attacks that land build charge (1 from champions and large or epic
  monsters, 0.5 from minions and small monsters, up to 8; it drains after 6s without a hit). At 4 or
  more, Q spends all of it to load **20-40 shots** that replace her basic attacks. They fire at **12 shots/s**,
  deal **20% AD** as physical damage, and can crit. Every eighth shot applies on-hit effects to its primary
  target, starting with the first. Each bullet ricochets to one more enemy within 450 (champions first) for
  **80%** of its damage including crits, but never carries on-hit effects.
- **W - Merulina:** summon and ride her board at a fixed **550 top speed** before slows. Attacks and abilities never
  stop or slow her, and **half of the damage she takes** after resistances goes to Merulina's own
  health (250-450 + 10% of Yareli's maximum). Merulina glides with momentum: she picks up speed, brakes
  quickly, loses speed in sharp turns and hooks onto a spot that is too close to carve onto. Her own
  fountain heals Merulina to full. Destroyed,
  dismissed or lost with Yareli, Merulina is gone for **45s** (ability haste does not shorten it).
- **E - Sea Snares:** a bubble that builds to top speed over 2.5s while chasing one enemy. It starts chasing
  when aimed at an enemy within 800, or when an enemy comes within 412.5 of the hovering bubble. It hovers for up
  to 3.5s. 40-120 (+35% AP) magic damage, a
  30-40% slow and 10-18% more damage taken for 3s, and a mark for 4s.
- **R - Riptide:** a vortex with a 300 radius. After a 0.75s warning it contracts for 1s: the circle
  shrinks to a 100 radius while its pull grows from a weak drag you can walk out of to one you can't
  escape without a dash; whoever is outside the shrinking circle is free. Then it implodes: 100/175/250
  (+70% AP) magic damage and a 0.5s knock-up within 100 of its centre.

While she rides, a move order (a click or the movement keys) keeps firing at the target she is
attacking for as long as it stays near; **Stop** ends it. She only goes after a target on an attack
order or an attack-move, which hold her at range like any marksman.

Regression checks: `godot --headless --path . res://tests/yareli.tscn` (her kit) and
`res://tests/yareli_art.tscn` (clips, sockets, sounds, icons); see
[`characters/yareli/TEST.md`](./characters/yareli/TEST.md). Her look is an original design: the model,
rig, animations and sheets are built by the Blender scripts in
[`characters/yareli/art/`](./characters/yareli/art/), which also synthesize her sounds.

### Shadowsniper rework
- Upgrades unlock at **2 / 4 / 6 / 8 / 10** champion takedowns.
- **Q:** cost **20/35/50/65/80**; dash damage **50/75/100/125/150 +75% bonus AD**.
  At 2 takedowns, hold a **5-second** leaping basic attack with **+25 range** and
  **150% damage, including on-hit damage**; it can crit. R takes priority without consuming Q.
  The ability dash moves at **3000 speed**, followed by **0.2s recovery**.
- **W:** cooldown **17/16/15/14/13s**; both hits break shields, reduce healing by 40%
  and slow by 25% for 3s. The crescent gains **60% AP**, the recast **100% AP**.
  At 4 takedowns, initial range becomes **1000**; the sweep silences for **0.7s**
  and slows **90% -> 25% over 1s**, then 25% for 2s.
  Backflip at **0.2s**, sweep at **0.35s**, then **0.25s landing recovery**.
- **E:** cooldown **45/41/37/33/29s**, usable in combat. A **2-second invisible channel**
  permits movement at **70% speed**. Eligible enemies are listed before casting and warned
  immediately when it starts; only warned enemies still eligible at completion are marked.
  Recasting E, attacking, casting, Stop, recall or hard interruption cancels without refund.
  The howl is quieter; the caster-position visual is allied-only while invisible.
- **R:** stealth after **0.4s**. Empowered attack: **400 range**, **150% total AD**, can crit.
  Draw the back sword for **0.5s**, remaining invisible until takeoff.
  Recast: **0.35s startup**, **360-unit dash at 1200 speed**, **0.3s recovery**.
  Damage: **(150/275/400 +75% bonus AD) x (1 + 0.75 x target missing-health fraction)**.
- **Empowered Q/R attacks:** draw, home at **1600 speed**, embed, tear out for damage after
  **0.18s**, follow through for **0.12s**, then resheathe for **0.35s**, including after a kill.
  Ordinary CC, movement commands and target stealth cannot cancel them. Suppression, pins,
  displacement, death or a target moving over **2000 units** away cancel before impact.
  They cannot start while stunned or against untargetability; a target becoming untargetable
  afterward is followed but takes no damage or on-hits while untargetable.
- **Passive:** **10-30 by level +25% total AD +60% AP over 2s**, up to **3x at 10% HP**.
  Minion/monster damage reduction scales from **50% at level 1** to **0% at level 18**.
  Bleed executes non-champion/non-epic enemies below the higher of **5% max HP** or
  **10-250 HP at levels 1-21**. At 10 takedowns, bleed doubles and becomes true damage.
- Shorter hair, a redder eye, a full W backflip and budgeted bleed effects.
  The optimized character folder is approximately **6.35 MB**.

Regression checks: `godot --headless --path . res://tests/shadowsniper_rework.tscn`.

## Share with other devices
Double-click **Share.bat**. It creates two files in `export/`:
- **CusOba-portable.zip** - the whole game with all characters *and* Godot. Unzip it anywhere
  and double-click `Play.bat`. Nothing needs to be installed.
- **characters.zip** - only the `characters/` folder, for a device that already has this game
  version. Unzip it over that copy's `characters/` folder and press **Reload content**.

Characters can use engine features newer than an old copy of the game, so the portable zip is
the safe choice. When you host, joining friends get your characters automatically either way.

### Bot difficulty
Each bot in the lobby has a difficulty (the host picks it next to the bot; new bots use the last choice):
- **Brick** - barely plays: slow reactions, no aim prediction, random skills, items and fights.
- **Normal** - a competent player: last hits, trades when it's favorable, leads its skillshots,
  respects turrets, sometimes dodges (human-like reaction time), recalls and builds sensibly.
- **Scripting** - frame-perfect. Reads every visible cast, skillshot, dash, zone and telegraph and
  dodges it (with dashes, blinks, parries, stasis or Flash when walking isn't enough), orb-walks and
  kites at exact range, predicts last hits from every attack in flight, tracks your cooldowns,
  computes kill windows from all abilities/items/summoners after resistances, only dives when it's
  safe, hides behind minions from hooks, adapts its build to your team (boots, resistances,
  anti-heal) and plays the map (defends, pushes while you're dead, groups up to siege).

Bots understand abilities by reading their effects (`scripts/ai/bot_kit.gd`), so custom characters
work too; the bundled ones also have curated builds and skill orders.

### Bot lanes and intelligence
Each bot has only a **position** and **difficulty/intelligence** (host picks them in the lobby).
Difficulty remains Brick, Normal or Scripting. There are no personality presets.

| Position | |
|---|---|
| Any position | fills the map's free roles in order (default) |
| Toplane / Midlane / ADC | goes to that lane (on maps that have it) |
| Jungle | jungles (maps with a jungle) |
| Support | sticks to its ADC, leaves the farm, helps allies fighting nearby |

Normal and Scripting bots also play by their champion's **class** (`BotKit.CLASSES`, or
`"rules": {"class": ...}` in character.json): assassins pick off low-health squishies and wait until
their target is alone, tanks lead fights and peel, supports stay with their lane partner and leave
the farm, marksmen and mages hit whatever is closest and safe. All of them get bolder with allies
around and play safe when alone with enemies missing, take Dragon with nearby teammates (or when
the enemy is down a champion), respect turrets more but dive for certain kills, and push towers
when the enemy team is down a champion. A jungler that falls behind farms a lane to catch up;
supports and junglers switch to Oracle Lens from level 7. After their first three core items, bots
buy what the item suggestions recommend (see Autobuy).
Jungle bots start with an available companion and potion on both Rift and Twisted Treeline.

## Controls
Default keys - **every key can be changed in Settings** (main menu, lobby, or Esc in a match).
The bottom of the screen always shows your current keys.

**Colorblind mode** (Settings > Accessibility) applies immediately and is saved locally. Your HP
bar is gold, allies are blue, enemies are orange with a diamond next to their bar, and neutral
units are gray. The HUD health bar and ground rings use the same palette.

| | |
|---|---|
| Right mouse | move / attack (hold to keep moving). Turrets, inhibitors and the Nexus can't be clicked or attack-moved onto while they are still protected. |
| Q W E R | quick cast on press by default. Hovering an ability on the bar shows its range around your champion and on the minimap. Settings also offers quick cast with an indicator on release and normal cast with left-click confirmation. Right-click cancels an armed cast. Targeted spells and ground-targeted areas cast out of range walk you into range first, then cast (like League); skillshots, dashes and blinks go off right away. Charged abilities (Link's Great Spin and Light Arrow, Sion's Q) always charge while you hold the key and fire when you let go; S cancels a charge. |
| C | ability select, for abilities with several selectable versions (Link's gadgets): hold for a wheel at the cursor and flick toward one (or use the mouse wheel / 1-9 while holding), tap to swap back to the previous one. Also clickable in the tray above the ability. |
| Ctrl + Q W E R | spend a skill point (or click the **+** above an ability) |
| Alt + Q W E R | spend an empower point, for characters that have them (or click **UP**) |
| Shift | show detailed ability numbers and scaling in champion select or while hovering the ability bar |
| D / F | summoner spells (Flash, Ignite... picked in the lobby). Most instant summoners work through attacks, channels and crowd control, including suppression, without cleansing it. Flash and Teleport cannot start while stunned or suppressed. Stasis, explicit summoner locks and death still block summoners; channelled summoners have stricter start conditions. Flash during an ability channel moves its origin. |
| 1 2 3 5 6 7 | use item actives (aimed ones work like abilities). Drag an item onto another slot to move it - anywhere, not only in the shop. |
| 4 | Trinket (swap it in the shop). **Stealth Ward** (default): 2 charges, recharging in 210-120 s by average level; wards turn invisible to enemies after 1 second, see 900 around them for 90-120 s and take 3 basic attacks; at most 3 per player. **Oracle Lens**: an 8 s sweep around you that reveals and blinds hidden enemy wards within 600 and shows stealthed enemies as outlines; recharges in 90-60 s. **Farsight Alteration** (level 9+): a visible ward up to 4000 away that sees 500 until killed (1 basic attack), at most 3; recharges in 198-99 s. A swapped-in trinket starts recharging (at most 60 s; ready at once in the first 90 s). Not available in ARAM. |
| P | shop (buy and sell at your base or while dead, including in Practice). **Undo** (or Ctrl+Z) takes back your last buys/sells while you're still shopping. Click for details; right-click or double-click to buy, including from the build row. Right-click an item you can't afford yet to **quick buy** its parts: the combination of components that uses the most gold. Shift+right-click removes a build entry. |
| A | arm attack-move, then left-click to issue it. Settings can choose the nearest enemy to you instead of the cursor and bind a separate instant Attack Move Click key. |
| Backtick (` or ^ on QWERTZ) | target only champions with direct clicks and targeted spells; does not filter attack-move. In the default hold mode, holding it works while held and a quick tap switches it on or off; Settings > Gameplay can make the key a pure toggle or always on. The **Champions only** button above the minimap toggles it too. |
| S | stop |
| B | recall to base (a 0.5s startup, then 8s; cancelled by damage, moving, placing a ward, or activating Oracle Lens) |
| Y or Z | lock/unlock camera (edge-pan or arrow keys when unlocked; speed in Settings), hold Space = center on your champion. A locked camera stays exactly on your champion. |
| Mouse wheel | zoom |
| Tab | hold to show the scoreboard (with creep score); release to close it. Hover an item to inspect it. |
| Tab (jungle timers) | the scoreboard lists every jungle camp's respawn time on maps with a jungle; click one to ping its timer to your team ("Dragon spawns at 12:30"), which also shows in the kill feed |
| G / V / H | hold G for the tactical ping wheel, V for an immediate retreat ping, hold H for the vision wheel. Flick toward an option and release, or tap for Attention / Enemy Vision. Aim at the battlefield or minimap; only teammates see the markers. Artwork is temporary. |
| Esc | menu (Resume / **Settings** / leave) |
| F11 or Alt+Enter | toggle windowed / last chosen borderless or exclusive fullscreen (also Settings > Display; saved). Fullscreen keeps the cursor on the game screen for edge panning; Alt+Tab releases it. |
| F1 / F2 / F3 / F4 | Practice only: level up / +1000 gold / reset cooldowns & mana / max ability ranks |
| Minimap | left-click and drag to look around without changing camera lock; right-click to move there |

**HUD:** the top right shows your K / D / A, creep score and the game time, with FPS (and your ping
online) below. Kills appear underneath with the killer's portrait (smaller portraits for assists),
crossed swords and the victim, in blue (your team) or red (enemies). The minimap shows champions as
their portraits in blue or red circles (yours in gold) and draws the route you're walking as a white
line. Critical damage numbers are larger and end in **!**. Your keystone rune sits on your portrait with its
cooldown and stacks; keystones also play their own visuals when they go off (Electrocute lightning, Dark Harvest's
scythe and soul, Demolish crystals, Comet, Aery, Glacial ice...).

**Stealth:** you and your allies see a stealthed champion as a see-through violet shimmer with an outline. Enemies
who reveal it (standing close, a Control Ward, reveal effects, or hitting it) only see a flashing outline.
Basic attacks reveal the attacker to the target's team for 2 seconds, even from fog or stealth.

**WASD mode** (Settings > Controls): W A S D walk, **left-click directly targets an enemy**
(one attack, then you keep walking while you hold a direction), right-click still moves/attacks.
Abilities move to Q E R F, summoner spells to Space / Shift, attack-move to X - all changeable.

**Action mode** (Settings > Controls > Action, Genshin-style) plays like an action game: W A S D walk,
the camera always stays on you, and attacks and skills **target automatically**, like Genshin Impact.
Each goes to the enemy with the best score - 70% how close it is, 30% how close it is to where your
mouse points - with enemy champions counting 1.5x, the enemy you're already fighting 1.2x, and only
units on screen. A white arrow marks that enemy; pointing right at a unit picks it.

| Action mode | |
|---|---|
| Left mouse | attack the marked enemy. **Hold** to keep fighting: moves on to the next enemy and switches to an enemy champion that shows up. Hold it **while walking** to attack whenever an attack is ready and keep walking in between. A tap is exactly one attack. |
| E / R / F | your first three abilities, cast instantly at the marked enemy (leading moving targets). Heals and shields go to the most wounded ally (or you), dashes and blinks where you walk (else toward the mouse), wards where you point. With no enemy on screen, skills go toward the mouse. |
| Q | ultimate (Genshin's "burst"); targeted ultimates never go to minions |
| Shift / Space | summoner spells 1 / 2: Flash blinks where you walk; Ignite and Exhaust only pick champions |
| Hold right mouse | aim yourself: attacks hit what you point at, skills go exactly to the mouse (Settings > Ability casting applies here) |

Everything else works as above (Ctrl + E R F Q levels up, items 1 2 3 5 6 7, ward 4, B, P, Tab, G / V / H),
and every key can be changed. Test it with
`godot --headless --path . -- --auto=practice --map=arena --char=gizmo --action --fog=0 --bots_red=1 --actiontest`.

Key bindings saved by an older version keep working; new actions (like the ward trinket) take their
default key only if it's free, otherwise a spare one (the trinket then uses T).

Destroy the enemy **Nexus** to win. On **Two Lanes**, destroy a lane's turrets and inhibitor to
open up the two Nexus turrets. The Nexus is vulnerable only while at least one inhibitor and both
Nexus turrets are down. A destroyed inhibitor gives the opposing team super minions in that lane
until it respawns five minutes later. On **Bridge**, clear the lane turrets to expose the Nexus.
Your fountain heals and refills mana; the enemy fountain deals damage.

### ARAM (Standard) and ARAM Mayhem
In Practice or an online lobby, open **Map** and choose **ARAM (Standard)** for a match
without augments or **ARAM Mayhem** to play with augments. In both modes, pick one of two
random champion cards; if you don't pick, you get the first card. Both use a one-lane Bridge
variant with brush, an inhibitor and two Nexus turrets per team. Regular Bridge is unchanged.

- Start at level 3 with 1,400 gold and earn passive gold (44 per 10 seconds from 1:00) and XP.
  There is no Recall, allied fountain healing or ward trinket. Shop before leaving base or while
  dead. Mark and Clarity are available; Teleport and Smite are not.
- In **Mayhem only**, at levels **3, 7, 11 and 15**, pick one of three **Silver, Gold or Prismatic** augments in
  the HUD. Each card can be rerolled once. Picks survive death, and bots choose their own.
  The 22 augments are original CusOba effects, not a copy of League's augment roster.
- Green health relics restore health and mana on pickup, then pulse to heal and restore mana
  to nearby champions on either team. The minimap shows which relics are active.

### All Random URF
Choose **All Random URF** in the lobby's **Map** menu for a faster Aether Rift match, in
Practice or online. Pick from two random champion cards. Champions gain 300 ability,
summoner spell and item haste (one quarter of the base cooldown without other modifiers)
and 60 move speed before soft caps. Abilities cost no mana; health costs still apply.
The three lanes, jungle and objectives stay the same as on regular Aether Rift.

### Aether Rift (Summoner's Rift-style)
A 14,800 x 14,800 map laid out like Summoner's Rift: blue base bottom-left, red base top-right
(the red half is the blue half rotated 180 degrees), turrets, inhibitors, Nexus turrets and Nexus at
League's positions, three lanes (top, mid, bot), a river with the Dragon pit (bottom) and Baron pit
(top), and a jungle of winding paths on each side. The shop stands on your fountain platform.
Bots take lanes in the order mid, top, bot, **jungle**, support (`"lane_order"` in the map file);
a bot jungler swaps a summoner spell for Smite and starts with a jungle pet.
- **Brush:** standing in brush hides you from enemies outside it - they need a unit or ward inside
  that same brush to see in. You still see out. Basic attacks and targeted spells used from brush
  reveal you for 2 seconds; skillshots and area spells don't. Your own team shows faded while in
  brush. Brush works even with fog of war off.
- **Camps** (from 1:30, except Gromp and Krugs at 1:42): Blue Sentinel, Gromp, Murk Wolves
  (blue's top side), Raptors, Red Brambleback and Krugs (bot side), mirrored for red.
  Monsters fight whoever hits them (the whole camp),
  return home and heal if pulled beyond their leash, grow with the average champion level and give
  gold and experience to the killer. Epic monsters have separate local/global rewards.
  Buffs respawn after 5:00, other camps after 2:15.
- **Buffs:** Blue Sentinel grants Crest of Insight (2 min: ability haste, mana regen), Red Brambleback
  Crest of Cinders (2 min: attacks burn and slow, health regen). Killing a holder takes the buff over.
- **Rift Scuttler** (river, from 3:15): both sides spawn the first time. After both are killed,
  one river gets the next Scuttler after 2:30. Killing it leaves a speed shrine with vision.
- **Dragon** (from 5:00, every 5:00): elemental drakes give the whole team a permanent stacking
  bonus - Infernal (AD/AP), Mountain (armor/MR), Ocean (healing), Cloud (move speed). The 4th drake
  grants that element's Dragon Soul; afterwards the **Elder Dragon** spawns (Aspect of the Elder:
  your damage burns and executes champions below 20% health).
- **Baron Nashor** (from 20:00, every 6:00): Hand of Baron for the living team (3 min: AD/AP,
  4-second recall, nearby minions empowered). Dragon and Baron telegraph breath / acid attacks.
- **Jungle plants:** right-click a Blast Cone to launch nearby champions over terrain, a Scryer's
  Bloom to reveal the area ahead for your team, or Honeyfruit to drop five healing and mana pickups.
- The minimap shows camps (grey with a countdown while respawning), the top bar the drake count,
  and jungle buffs and your team's drakes are shown above the stats panel. Temporary ability and
  item buffs, including their remaining time and stacks, appear above the ability bar.

- **Levels & abilities:** XP comes from nearby kills, not elapsed time. The level cap is 21.
  In solo lane, a regular wave plus one melee minion grants level 2. Like League, a lone champion
  gets 93% of a lane minion's XP and nearby allies split 116% (patch 11.24).
  Minion XP reaches 1,400 units; champion-death XP reaches 1,600.
  Actual last hitters and champion kill/assist contributors retain their XP regardless of distance.
  You start with one skill point and earn one per level up to 18; levels 19-21 only give stats. Q/W/E go to rank 5, R to rank 3
  (at levels 6/11/16).
- **Minions** get upgrades every 90 seconds. Melee, caster and cannon minions have 15% more max HP
  than the earlier balance (548.55, 340.4 and 1048.8 HP at the start, respectively); supers and the
  share of minion HP removed by turret shots are unchanged. On Rift, minions have a base speed of 325
  and waves spawn every 30 seconds from 1:05. Other maps retain their own pacing. Minions use sizes
  (48 melee/caster, 65 cannon/super) and damage rules (half damage to champions, reduced damage to
  structures). They target like League's: the closest enemy minion first, then the closest champion -
  but a champion that hits an allied champion with a basic attack or a targeted spell (not a
  skillshot) draws every nearby minion, and minions also answer enemies attacking their allies.
  They keep a target until something more important shows up, and give up long chases.
- **Homeguard:** from 20:00 on Aether Rift, leaving your fountain out of champion combat grants
  a movement speed boost that decays over eight seconds.
- **Stats & mana:** health, mana (casters only - abilities cost mana), attack damage, ability power,
  attack speed, armor, magic resist, crit, ability haste, penetration, life steal/omnivamp, tenacity,
  move speed... shown in the bottom-left panel.
- **Abilities and terrain/structures:** skillshots and dashes go over walls (a dash ending inside
  one lands next to it); knockbacks and charges like Sion's R still stop at walls. Abilities don't
  damage turrets, inhibitors or the Nexus unless they say so - basic attacks and their on-hit effects
  do. On Rift, basic attacks hit structures for base AD + max(bonus AD, 60% AP)
  (magic damage when 60% AP beats your bonus AD), and never crit them.
- **Gold & items:** you start with 500 gold and earn 20.4 passive gold per 10 seconds from 1:50.
  Melee/caster/cannon last hits grant 21/14/60-90 gold. Champion and turret rewards follow the
  historical economy described below. The shop has a mixed-era League-inspired catalog
  (mythics, legendaries, components, boots, potions, elixirs,
  jungle items) with their stats and effects; recipes subtract owned components, only one Mythic and
  one pair of boots. Normal items sell for 70%; Prismatic items sell for 2000g.
  **Mythic classifications/passive bonuses follow 11.24:** Infinity Edge, Navori, Guinsoo's
  and Youmuu's are Legendary; Kraken Slayer, Shieldbow, Mandate, Sunfire and Chemtank are Mythic.
  Later items such as Heartsteel, Jak'Sho and Radiant Virtue remain as Legendary extras.
  Existing mixed-era item stats/mechanics are retained; this is not a complete 11.24 item rewrite.
- **Minion last-hit assist (custom):** the amber portion of an enemy minion's HP bar shows the
  health removed by your guaranteed basic attack; pale yellow means lethal. Crit is assumed only
  at 100%, never at 99%. Armor, penetration, typed shields and authored base attack damage are
  included along with guaranteed passive, item and status on-hits. Spellblade readiness, next-hit
  counters, Energize, short attached echoes, Lilly's loaded cards, Night Vigil and Margulon's
  full burst are evaluated without consuming anything. Mixed damage packets share shields and
  use the health remaining after earlier packets (including current-health on-hits). Bots'
  unused previews are not replicated; living human opponents receive authoritative
  predictions within max(1800, attack range + both unit radii + 200) world units.
  Distant predictions are cleared and return when the player comes back; there is no
  stale damage cache or reduced nearby refresh rate. Baron-enhanced minion reductions
  use the same pure modifier in the real hit and preview, including proc/AoE penalties.
  Minion Dematerializer is already available and its absorbed-type damage bonus applies.
  Chance-based effects below 100% are not promised as guaranteed damage.
  Ongoing burns and independent follow-up projectiles/summons are not part of this next-attack
  readout. Custom scripted attack replacements can provide a read-only `attack_preview` hook;
  the consuming `attack_override` hook is never called by the indicator.
  If no champion actually last-hits, the most recent champion who damaged it within 0.5 seconds
  or has an already-released attack still travelling to it gets 90% gold. Otherwise 50% gold is
  split among living nearby opponents. Each champion's center-to-center radius is
  max(700, current attack range + 100). Assist/nearby gold grants no CS or last-hit effects.
- **Historical economy (11.24):** champion kills use first blood, kill/death streaks, farming
  bounties, losing-team reductions, a 1,000g per-kill cap and excess-shutdown carry.
  Damage/CC and indirect heal/shield/buff assists use 15-second credit. Executions do not
  award a team kill, first blood or a shutdown. Negative streaks recover through kills,
  assists and each 1,000 farm gold, so farming between Sion deaths still matters.
  The existing 12.8-style Sion kit is retained, without the later zombie-turret penalty.
  Rift outer towers have five 160g plates until 14:00, per-plate resistance, 20-second
  Bulwark, ranged/minion reductions, early Top/Mid fortification and historical backdoor protection.
  Tower local gold reaches 1,200 units; a recent contributor within 2,500 or the actual killer
  also qualifies. Local rewards and the 150g first-tower bonus are shared; each teammate gets
  50g globally. Outer/inner/base tower local pools are 250/300/50g; side inner towers add 250g.
- **Objective bounties:** after 14:00, a disadvantaged Rift team receives 15-second activation
  warnings and 15-second linger. Outer towers award 250-400g, other towers 400-640g and
  supported epic monsters 500-800g, split across all teammates including dead/distant players.
  Eligible towers/monsters are highlighted on the minimap; tower bars and Tab show the state.
  **Activation is approximate, not Riot's private formula:** deficit = earned-gold difference +
  0.25 x XP difference + 400 x turret difference + 250 x drake difference.
  Threshold = max(2,000, 10% of the richer team's earned gold); the bonus scales from 1x to 1.6x
  as the deficit rises from one to two thresholds. Historical timers/payouts are separate from
  this approved approximation. Item versions and custom jungle combat/buff rules remain mixed-era.
  All multiplayer peers need the current update (protocol 32).
- **Fog of war:** you only see what your team sees (champions, minions, towers, wards; walls block
  sight). The host can turn it off in the lobby; the Training Arena has none.
- **Autobuy:** turn it on in the shop (or Settings). Whenever you're in your base or dead, it buys your
  build for that character in order. It validates Mythic/unique conflicts before spending gold,
  buys a finished item directly when affordable, and otherwise selects the best combination of
  missing components that fits the inventory, including repeated components and upgrades.
  A slot-blocked goal can yield to a later combining purchase; an unaffordable goal keeps its
  priority. Level/Footwear restrictions defer the goal. Invalid goals are skipped with an
  explicit notice. Make a
  build in the shop (Ctrl+click items or "Add to build") - until then it follows the shop's
  **suggested items** (default) or the character's **preset build** (switch it next to the
  suggestions). Builds are saved per character.

- **Recommended items:** the shop opens to groups of up to three suggestions. The **All items** tab
  keeps the full catalog, and search/categories work in either tab. Fresh inventories get starting
  item suggestions; Smite users are shown the three jungle companions until they own one, including
  on Twisted Treeline.
  Hover an item for its reason; these are approximate suggestions, not guaranteed optimal builds.
  The top of the shop's lower panel also shows the 3 best items to buy next, like
  League's recommended items, with the reason ("core build", "mythic first", "boots",
  "anti-heal vs Mender", "vs magic damage", "vs tanky enemies"...). They follow your champion's
  class, its preset build, what you own and the enemy team (their damage type, healing and
  tankiness, and whether you're behind). Click one to inspect it, right-click to buy.
- **Summoner spells:** pick two in the lobby (next to "Spells"): Flash, Ghost, Heal, Barrier, Exhaust,
  Ignite, Cleanse, Teleport (channel 4s to an allied tower; minions and wards too after 10:00) and
  Smite (600 true damage to a monster, minion or pet - secure buffs, Dragon and Baron), plus the ARAM spells Clarity and Mark
  (snowball - recast to dash to whoever it hit). Values are from LoL patch 13.24. They're JSON files
  in `summoners/`, so you can edit them or make your own (see MODDING.md).

## Rune pages
Choose **Runes** in the lobby to set your primary and secondary paths and three stat shards.
Applying a page saves the selected runes for that champion, including unnamed custom edits;
they are restored when you pick the champion again or restart the game.
The host can select a bot's name to edit its page. Unedited pages use a preset for the champion's role.
Champions whose spells scale with AD (Gizmo, Zeri...) count as marksmen or bruisers even with mana,
so their preset and Adaptive Force give attack damage. In a match your keystone sits on your portrait
with its cooldown and stacks, and its name pops up above your champion when it goes off.
The roster mixes historical League patches. Hover a rune in the editor to see its version.
Phase Rush and Stormraider's Surge are separate choices. Lethal Tempo uses the 12.19 version:
six stacks increase range and lift the attack speed cap. Effects are adapted to CusOba's
combat, shop, and vision systems.

Hold **Tab** and click **Rune actions** to use Biscuits, Predator, Minion Dematerializer,
Unsealed Spellbook, Perfect Timing's Stopwatch, or Triple Tonic's elixirs.
Hexflash uses your normal Flash key while Flash is on cooldown.

## Playing with friends
1. Host: **Host game** (default UDP port 7777). The lobby shows your local IPs.
2. Friends: enter the host's IP, **Join game**.
3. Everyone picks a character and team; the host adds bots if wanted and presses **Start**.

Only the host needs the character files - they're sent to everyone on join: the guest's copy of the game
compares its own files with the host's and fetches only the ones that differ, so joining with the same
characters takes a second, and a missing character about a minute per 200 MB. To share a guest's
character, choose **Suggest a character...** in the online lobby and select its folder (the one
containing `character.json`). The host can review it under **Character suggestions** and approve
or decline it. Approved characters appear for everyone right away, including guests who join
later. Approval lasts until the hosted session ends and does not write files to disk.

Suggestions support JSON, PNG and WebP (up to 8 MiB total and 64 files). Use a unique folder name
with letters, digits, underscores or hyphens. Each guest can have one pending suggestion, and
the host can approve up to eight guest characters per session. Only approve characters you trust.
Everyone needs the same game version.

For play over the internet either forward UDP port 7777 on the host's router, or (easier)
all join the same virtual LAN, e.g. [Tailscale](https://tailscale.com) or ZeroTier, and use the host's VPN IP.
2-4 players is the target; up to 8 can connect. If someone disconnects mid-match a bot takes over.

## Make your own characters
See **[characters/MODDING.md](characters/MODDING.md)** - stats, abilities, the effect building
blocks (projectiles, explosions, dashes, teleports, shields, heals, stuns, slows, DoTs, summons,
traps, knockbacks, beams, zones...), passives and sprites. The bundled characters show most of it:

- **Ember** - fire mage (fireball, burning ground, blink, meteor shower; abilities in separate files)
- **Gizmo** - marksman (piercing bolt, hidden bear traps, rocket jump, turret)
- **Mender** - support (heal-or-damage orb, hook, healing zone, team shield)
- **Honk Lord** - a goose. Custom pixel-art sprite sheet and goslings.
- **Clorinde** - Genshin Impact's duelist: a recast ability (Night Vigil turns her sword into piercing
  pistol shots, recast to lunge), Bond of Life (healing debt that heal bonuses turn into huge heals),
  a point-blank flashbang, a blade wave that calls her Nightvigil Shade to join her next attacks, adaptive
  AD/AP damage and a point-and-click ultimate that blinks her around the target ten times in half a second.
  3D-rendered 8-direction sprites with a second animation set while her pistol is drawn and afterimages;
  her effects sit on her pistol and blade (sprite sockets), her sword trails are drawn by the engine, her
  sounds are synthesized, and her lunge has start and end lag that keeps your attack order and buffers
  the next key. With `--models` she is drawn from her 3D model instead: she turns freely, aims her pistol
  and her lunge exactly where they go, and moves from one animation into the next. See
  `characters/clorinde/TEST.md`.
- **G.** - axe bruiser who grows stronger with every kill and empowers abilities of his choice
  at 50/100/150/200 stacks. In manual quick casting, hold Q to show its range and release to cast.
- **Ava** - corrupted summoner with Jürgen and scarab companions, a parrying greatshield and
  a temporary WEAPON stance.
- **Zeri** - Summoner's Rift patch 16.23 recreation, with a separate right-click zap and aimed Q,
  terrain-powered W and E, and R chain lightning. Read the green battery bar below mana.
  Stat growth stops at 18 even on maps that allow levels 19-21.
- **Sion** - Summoner's Rift patch 12.8 recreation. Unlike the default aim-and-release controls,
  pressing Q immediately starts charging the axe in the cursor's direction; release to swing.
  W stacks permanent health and can detonate its shield, and E hurls minions through enemies.
  Steer R with the cursor and press the R binding again to end the charge early. After death,
  Sion rises briefly; any ability key activates his one-use Death Surge. Drawn with 8-direction sheets
  rendered from his animated model (`tools/sion_sprites/`): the Q charge and smash, R's charge and slam,
  and the risen Sion fighting without his axe each have their own animations. Uses CusOba's terrain,
  items, runes, and match rules.
- **Nad** - support built on stuns, displacement and time manipulation: a point-and-click water jet
  that slams enemies into walls for a share of their max health (more against high armor), a spectral wall
  nobody can walk through (attacks and spells pass), a 3-second stun from across the screen, and an
  ultimate that speeds up any champion she picks while shattering every enemy around her. Her passive
  gives her 33% more gold, but items give her 10% less stats.
- **Link** - The Legend of Zelda's Hero of Hyrule, a high-skill skirmisher (Top or Jungle). Master Sword
  beams while he's above 90% health; a three-strike combo whose third strike is a Spin Attack (hold Q for a
  Great Spin); a Hylian Shield whose Perfect Parry (the first 0.3 s) reflects projectiles and staggers melee
  attackers; an Adventurer's Pouch of six gadgets with their own cooldowns, picked with the C wheel - Remote
  Bomb, Boomerang, Hookshot, Cryonis, Stasis and Fairy Bottle - that combine with each other, the sword, the
  shield and the terrain (bomb jumps over walls, shattering ice with a bomb, launching a bomb frozen in Stasis,
  hookshotting onto his own ice pillar for a lookout, ricochets...); and a charged Light Arrow that crosses
  the map. Both AD and AP builds work (the shop offers both). Bots never pick him. See
  `characters/link/TEST.md` for what to try.

Zeri's numbers are based on the [16.23 client data](https://raw.communitydragon.org/16.23/game/data/characters/zeri/zeri.bin.json).
She uses CusOba's built-in visuals, older item pool, and collision rules. Wall abilities do not
grant League-specific vision, and pellet timing, wall-ride paths, and unusual on-hit interactions
are approximations. Run her gameplay checks with
`godot --headless --path . -- --auto=practice --map=arena --char=zeri --selftest=zeri`.

Ember and Clorinde show explicit per-rank numbers (`[70, 105, 140, 175, 210]`); the others scale automatically.

## Items
`items/*.json` - one file per item, same effect system as abilities (passives are triggers, actives
are like abilities). See the "Items" section of MODDING.md. Test items without playing:
```
godot --headless --path . -- --auto=practice --map=arena --itemtest=kraken_slayer,sheen --char=gizmo --steps=attack:4,cast:q,stats
```

Quick test of a character from the command line:
```
godot --path . -- --auto=practice --map=arena --selftest --only=ember
```

### Adjusted Prismatic items

Buy **Prismatic Item Anvil (4000g)** in the shop. It is consumed immediately and opens
**three distinct, semi-random offers**, biased toward useful champion stats. Choose one
at no additional cost. **Each offer can be refreshed once**, independently; refreshed
offers do not repeat items already shown by that anvil. Owned/invalid items are excluded.
The exact Riot weighting is private, so the stat-weighted draw is an approximation.
The per-offer refresh rule is our chosen adaptation, not current Arena's shared reroll bank.

One free item slot is required and reserved until selection. Hide/reopen the picker from
the shop; leaving the shop retains the offers but pauses selection. Rolls and selections
cannot be undone. Prismatic items cannot be purchased directly, can coexist with your
Mythic, **count as Legendary items for Mythic passives**, and sell for **2000g**.
Bots automatically resolve an anvil in their build while shopping.

The 25-item pool uses original procedural icons and adjusted stats/passives for this economy:

- **Armor/frontline:** Cloak of Starry Night, Darksteel Talons, Eleisa's Miracle,
  Force of Entropy, Hemomancer's Helm, Reverberation, Shield of Molten Stone.
- **Attacks/hybrid:** Diamond-Tipped Spear, Flesheater, Fulmination, Hamstringer,
  Hexbolt Companion, Kinkou Jitte, Mirage Blade, Reality Fracture, Sword of the Divine.
- **Spells:** Cruelty, Detonation Orb, Lightning Rod, Moonflair Spellblade, Pyromancer's Cloak.
- **Team support:** Empyrean Promise, Puppeteer, Sanguine Gift, Twin Mask.

Existing normal items have no duplicate Arena versions. Round-dependent items are excluded:
Black Hole Gauntlet, Demon King's Crown, Dragonheart, Decapitator, Gambler's Blade,
Innervating Locket, Reaper's Toll, Regicide, Runecarver, Talisman of Ascension and Twilight's Edge.
Reverberation continuously converts attack speed to capped HP instead of taking a round snapshot;
Sanguine Gift's residual bank resets on death. Twin Mask uses the nearest living teammate,
with copy caps and no recursive mirrored-stat scaling.

Source mechanics: [Arena selections](https://wiki.leagueoflegends.com/en-us/Arena#Selection_screens_&_rerolling)
and [Prismatic item list](https://wiki.leagueoflegends.com/en-us/Prismatic_Item).
Focused regression: `godot_console --headless --path . --max-fps 120 res://tests/prismatic_shop.tscn --quit-after 3600`.

## Maps
**Twisted Treeline** is available in the normal map selector. Its 12,000 x 5,600
layout follows the supplied horizontal Treeline reference: rounded stone bases, a shallow
top-lane dip, an almost straight bottom lane, curved base-side walls, a central ridge,
five lower jungle islands and the crescent beneath the northern Vilemaw pocket.
There are three turrets and an inhibitor per lane, and one Nexus turret per base.
Camp, altar and Ghost Relic positions follow the revised, compact jungle.
Each side has wolves (one giant/two lesser) in the upper jungle clearing, wraiths
(one large/two lesser) in the inner lower clearing, and golems (one big/one lesser)
in the outer clearing beside bottom lane, matching the supplied monster-location reference.
The earlier camp-location reference places all three inside island-shaped pockets;
the enclosing collision walls leave those camp pockets open and reachable.
The map now reconstructs its final **9.22** version, before removal:

- **Turrets:** original Treeline-only armored sentinels with hollow helmets,
  layered shoulder plates, torn robes, circular stone plinths and tall crystal staffs.
  Staff glow/projectile origins match the artwork; blue/violet energy identifies teams.
  This small illustration is loaded during match preparation, not lobby startup.
  [Historical turret statistics](https://wiki.leagueoflegends.com/en-us/Twisted_Treeline#Inner_turret):
  outer/inner/inhibitor/Nexus HP is 900/1100/1500/1900 plus 250 per enemy champion;
  base AD is 152/160/170/150, increasing by 4 per minute up to 180/188/250/250.
  Attack speeds are 0.833/0.833/1.25/2.083, with 100 base armor/MR.
  Only Nexus turrets regenerate 1 HP per second. Each turret grants 100 gold to
  every allied champion, without local gold or XP. Existing backdoor defenses remain.
- **Altars:** unlock at 2:30; nine-second solo capture, contested capture pauses,
  abandoned progress decays, 90-second seal, and 80 gold per teammate. One grants
  10% movement speed; both restore 1% maximum health on minion/monster kills.
- **Ghost Relic:** unlocks at 2:30 and respawns after 90 seconds; restores level-scaled
  health/mana and grants a decaying five-second movement-speed boost.
- **Vilemaw:** spawns in the north pit at 10:00, respawns six minutes after death,
  attacks with resistance corrosion, web pulls and warned line slams.
  Living allies receive three minutes of **Crest of Crushing Wrath**: ghosting,
  empowered nearby minions and enemy-minion fear. The crest is lost on death.
- **Shared shop (intentional customization):** the normal item catalog, including
  Mythics and Prismatics, plus Wooglet's Witchcap, original legendary Moonflair
  Spellblade, Lord Van Damm's Pillager and all nine Timeworn support items.
  Shared items keep their normal stats/effects and are not processed a second time
  by the historical item helper; champion builds no longer substitute old items.
  Corrupting Potion uses its high-health **5.22 launch** version in every mode:
  150 HP/50 mana over 12 seconds and 15-30 level-scaled burn damage.
- **Map rules:** 850 starting gold, waves at 0:45, ordinary camps at 1:05 and
  75-second full-clear respawns; historical XP progression, 40% CDR cap (45% with
  Cosmic Insight), turret stats/backdoor defenses and global turret rewards.
  Custom last-hit-assist/shared-minion-gold rules are disabled here.
  Arcane Sweeper replaces ward trinkets. Bots can capture safe, unlocked altars.
  Bot positions offer **Top / Jungle / Bottom**; old Mid/Support choices map to Bottom.
  No Dragon, Baron, Herald, grubs, river shrines or plants belonged to this map.
- **Death timers:** the [archived 2019 League curve](https://wiki.leagueoflegends.com/en-us/Death?oldid=2856248)
  replaces the overly short generic timer on Treeline only: 6-16 seconds at levels
  1-6, 21 at level 7, and 27.5-52.5 at levels 8-18, with the historical late-game
  increase capped at 50%. The source does not independently establish a
  Treeline-exclusive formula, so this is not claimed as an exact TT-only match.
- **Terrain/brush reference:** the supplied unedited in-game perspective is the
  primary visual guide; the hand-edited outline is only a checklist. The flat map
  now includes the fountain-front crescent, elongated upper island, altar-side
  rock, separate upper-camp brush, ridge-edge brush, altar flanks and the lower
  camp connector/southern island brush. Both halves share mirrored collision and
  brush contours. Elevation is intentionally omitted. Perspective, occlusion and
  the early-preview image prevent a verified pixel-exact final-patch reconstruction;
  its older stat/timer labels do not replace the established 9.22 gameplay rules.

The champion level cap is **18** here (including practice level-ups), without
changing the other maps' level cap. Per-level monster health/AD comes from the
wiki's detailed [wolf](https://wiki.leagueoflegends.com/en-us/Wolf_camp),
[wraith](https://wiki.leagueoflegends.com/en-us/Wraith_camp) and
[golem](https://wiki.leagueoflegends.com/en-us/Golem_camp) tooltip tables, not the
generic monster growth formula. Health caps at monster level 12; AD continues
through 18. Their native gold/XP bounties do not inherit the generic XP multiplier.
Treeline minions do not inherit the custom 15% health increase; melee minions use
the pre-9.23 **64 XP**, and caster attack damage starts at **24.5**.
[Wrath minion bonuses](https://wiki.leagueoflegends.com/en-us/Crest_of_Crushing_Wrath)
and [Ghost Relic](https://wiki.leagueoflegends.com/en-us/Ghost_Relic) values use their
historical pages. The Treeline wiki's cumulative XP column becomes arithmetically
inconsistent at level 16; this implementation uses its stated per-level increments
and sums them correctly: **13935 / 16290 / 19245** total XP for levels 16 / 17 / 18.

This is a **historical reconstruction, not an exact League executable port**.
Unpublished altar radii/multi-capturer rates, Vilemaw combat timings/distances,
Wrath aura/fear details and some support-item tuning are reconstructed.
Camp-level averaging/leashing, passive gold, champion-kill/farm bounties,
custom champion kits and most rune balance remain this game's shared baseline;
some common-item interactions also retain shared engine behavior.
Energy/fury restoration is not modeled because current champions have no such resource.
All artwork is original rather than copied from League.

Sources: [Treeline](https://wiki.leagueoflegends.com/en-us/Twisted_Treeline),
[Altars](https://wiki.leagueoflegends.com/en-us/Altar),
[Ghost Relic](https://wiki.leagueoflegends.com/en-us/Ghost_Relic),
[Vilemaw](https://wiki.leagueoflegends.com/en-us/Vilemaw),
[Wrath](https://wiki.leagueoflegends.com/en-us/Crest_of_Crushing_Wrath),
and [official 9.22 item facts](https://ddragon.leagueoflegends.com/cdn/9.22.1/data/en_US/item.json).
Regenerate the fact-only catalog with
`node tools/build_treeline_items.js <downloaded-9.22-item-json>`.
All multiplayer peers need the current update (**protocol 32**).
Focused verification: `godot_console --headless --path . tests\twisted_treeline.tscn --max-fps 120 --quit-after 3600`.

`maps/*.json`: size, walls, spawn, nexus, lanes (lists of points from blue to red),
towers (lane + order: 0 = outermost) and minion wave settings. A tower entry can use
`"kind": "inhibitor"` for a lane inhibitor or `"kind": "nexus_turret"` for a base turret.
Turrets and the Nexus use team-colored artwork. Turrets are drawn larger for visibility without changing
their collision or combat range. On Two Lanes, wave routes pass beside the Nexus turrets. At the end
of a lane, minions will advance on a vulnerable Nexus turret or Nexus even beyond their normal aggro range.
`"waves": {"rift": true, ...}` enables cannon and super minions. With `"mirror": true` you only
describe the blue half (copied left-right); `"mirror": "rotate"` copies it rotated 180 degrees
around the centre (diagonal maps - mirrored turrets join the lane they land on). Optional `"tower_stats"`, `"nexus_stats"` and
`"inhibitor_stats"` and `"minion_stats": {"melee": {...}, "ranged": {...}}` override the default stats (same names as
character stats). Also `"fog": false` (no fog of war), `"start_gold"`, `"start_level"`,
`"gold_per_second"` (default 2.04), `"gold_start"` (seconds, default 110), `"shop_anywhere"` and `"cheats"` (F1-F4 online). See `two_lanes.json`, `bridge.json` and `arena.json`.
`"historical_economy": true` enables the Rift plate/defense and objective-bounty rules.

Terrain and jungle (see `rift.json`):
- `"walls"`: rectangles `[x, y, w, h]` or polygons `{"poly": [[x, y], ...]}`. Any wall, brush,
  river, camp or plant entry can add `"mirror": false` to appear only once (e.g. walls crossing the mirror line).
- `"brush"`: polygons `[[x, y], ...]` that hide units inside (`"brush_reveal"`: seconds an attacker
  in brush stays revealed, default 2). `"river"`: water polygons (visual; `"river_color"`).
  Aether Rift uses brush along lane edges, at jungle entrances, by the river and in the two side-lane
  alcoves. The layout rotates symmetrically for both teams.
- `"camps"`: `{"kind": "blue" | "red" | "gromp" | "wolves" | "raptors" | "krugs" | "scuttle" | "dragon" | "baron",
  "pos": [x, y]}`, optional `"path"` (Scuttler route), `"first"` / `"respawn"` (seconds). Monster stats
  are in `scripts/units/monster.gd`, camp contents and rewards in `scripts/world/jungle.gd`.
  Twisted Treeline uses `treeline_wolves`, `treeline_wraiths`, `treeline_golems` and `vilemaw` so
  its historical camp populations do not change the existing Rift camps.
- `"plants"`: `{"plant": "blast_cone" | "scryers_bloom" | "honeyfruit", "pos": [x, y], "first": 75, "respawn": 300}`.
  The times are in seconds. A missing `first` spawns at match start; a missing `respawn` means it does not regrow.
- `"minion_move_speed"` overrides the default time-scaled minion speed on that map; individual
  `"minion_stats"` overrides still take precedence. `"homeguard_start"` enables Homeguard at that
  match time. `"single_scuttle_respawn": true` makes the Scuttler camps share one respawn.
- `"shop"`: where the shop stall is drawn (buying works on the fountain platform). `"lane_width"`:
  drawn half width of the lanes. `"lane_order"`: lane per player slot of a team, `-1` = jungle;
  `"lane_names"` for the lanes.
- `rift.json` is generated by `maps/tools/rift_gen.py` (Python with `shapely` and `pillow`): edit the
  paths, clearings, brush, camps and plants there and rerun it; it also writes a preview image.

### League-scale balance branch

Health and damage use direct values (no hidden multiplier). One world coordinate unit is the
distance unit for attack range, spell geometry and pathing; movement speed is in units per second.
Champion art is nominally 100 units tall. The default champion gameplay, pathing and selection
radii are 65, 35 and 100 units respectively. Left-click a visible unit to see its stats.
A 500-unit basic attack range is measured between gameplay edges; targeted spells (and summoner
spells like Ignite) measure their range from center to center, like League. Unbuffed champions
walk at 330-345 world units per second, compared with lane minions at 325.
The default camera zoom is 0.8x. Walking pace, camera zoom, and map dimensions are independent
of spell ranges, dash speeds, and projectile speeds.

Basic attacks have a cancelable windup, committed windup, hit or projectile release, locked recovery,
then cancelable recovery. An out-of-range target cancels early windup or makes a committed attack
miss. Spells with a cast time show a charge ring and a direction cue for aimed casts.
The custom maps keep their own layouts: Two Lanes is 14,400 by 7,800 units,
Bridge is 7,560 by 2,340, and Training Arena is 2,880 by 1,800. Aether Rift is 14,800 by 14,800 with
familiar structure, camp and pit positions, but uses its own terrain geometry.

Benchmarks include 90-second minion upgrades, 750-range turrets, 4,000 HP inhibitors,
and a 5,500 HP Nexus. Two Lanes uses the classic 1:05 first wave, a 30-second wave interval, and
cannons that become more frequent later in the match. The [League of Legends Wiki](https://wiki.leagueoflegends.com/en-us/Minion)
is a reference for scale, not a patch lock: custom spells, map layouts, minion growth, and the
existing item catalog are not replicas. Camp monsters are tuned so a level 1 champion can clear
them without a jungle item; the Rift Herald is not included.
Rift's plates and economy target 11.24 rather than the item catalog's mixed eras.

Focused economy regression (gold precedence/ranges, deterministic previews, XP, plates,
shutdowns and objective activation):
```
godot_console --headless --fixed-fps 60 --path . res://tests/match_economy.tscn --quit-after 1200
```

Run the lane and base siege integration test, and the Aether Rift test (layout, brush, jungle):

```
godot --headless --path . -- --auto=practice --map=two_lanes --selftest=balance
godot --headless --path . -- --auto=practice --map=arena --char=ember --selftest=windup
godot --headless --path . -- --auto=practice --map=rift --char=ember --selftest=rift
godot --headless --path . -- --auto=practice --map=arurf --selftest=arurf
godot --headless --path . -- --auto=practice --map=aram --bots_red=1 --selftest=aram
godot --headless --path . -- --auto=practice --map=aram_mayhem --bots_red=1 --selftest=mayhem
godot --headless --path . -- --auto=practice --map=arena --char=gizmo --selftest=feedback
```

The last one checks the League-parity fixes from playtesting: targeted ranges and walking into range,
Flash during casts, terrain and structure rules, minion stats and targeting, passive gold, quick buy,
item swaps, ward trinket, runes, kill feed, replication of the new HUD values and the camera.

## Visual effects
All 215 built-in items now have distinct original illustrated fallback icons: metal/enamel
gradients, relief trim, gems, bindings and family-specific silhouette variants. Authored custom
icons still take precedence. Mythic and Prismatic procs use replicated, throttled cosmetic
feedback; Lightning Rod/Cruelty have timed warning circles, Detonation Orb has a fuse,
Puppeteer shows stacks/strings, Pyromancer shows its blaze and Kinkou shows its timed weak side.
Markers disappear when their status ends and do not reveal hidden units.

Champion bonus attack speed now scales by `stats.attack_speed_ratio` independently of base AS.
Sion uses 0.679; existing custom champions default to their original base AS to preserve balance.
See `characters/ATTACK_SPEED_RATIOS.txt` for the placeholder list and examples.
Sion's zombie AS and Zeri's existing special conversion are preserved.
Focused verification: `godot_console --headless --path . --fixed-fps 60 res://tests/item_presentation.tscn`.
For native screenshots, append `-- --item_shots=<existing absolute output directory>`.

The local presentation pass uses a shared dark-blue, restrained-gold theme across champion select,
runes, bonuses, shop and HUD. Missing ability artwork gets an original effect-aware emblem rather
than initials; authored artwork is preserved. Rune/status emblems, stack labels and HUD buff timers
use the same visual language. These are original League-inspired graphics, not extracted League assets.
The HUD scales to stay clear of the minimap, and the shop stays inside the viewport at 1280x720.
Terrain uses quieter grass/water, worn stone lanes and softer foliage; unit rings and hit flashes
are less intrusive. This changes presentation only, not hitboxes, attack timing or effect ranges.

Hit impacts, slashes, explosions and smoke use the pixel-art packs in the project root
("Pixel Art VFX Impacts", "Pixel Art VFX - Warlock", "Pixel Art Animations - Slashes"). The sprite
sheets actually used are copied to `assets/vfx/`; the original pack folders have a `.gdignore` so Godot
doesn't import their hundreds of extra files. Effects are listed in `scripts/vfx/vfx.gd`, and characters
can choose them per ability (see MODDING.md, "Visual effects"). Everything else (rings, trails,
particles, telegraphs, the map art) is drawn procedurally.

Clorinde's sprites are rendered from an original 3D model that Python scripts build, rig and animate in
Blender 4.5 (`characters/clorinde/art/`: model, IK pose solver with cloth/hair simulation, 33
animations, muzzle flashes and lightning). `clorinde_render.py` renders the 8 directions and works out
where her muzzle and blade are in every frame; `clorinde_sheets.py` packs the sheets into
`characters/clorinde/sprites/` (lossy WebP), writes `sockets.json` and updates the sprite block of her
character.json (clips that were not re-rendered stay as they are). `clorinde_gltf.py` exports the same model
and animations as `model.glb` / `model.json` for `--models`. `clorinde_sounds.py` synthesizes her
sounds into `characters/clorinde/sfx/`. Godot ignores the `.py` files.

Link's sprites, props, icons and portrait come the same way from an original model built, rigged and
animated by Python scripts for Blender 4.5 (`characters/link/art/`, rebuild commands in its README); his
sprite block is the generated `characters/link/sprite.json`. His sounds are named cues
(`characters/link/sfx/README.md`) that fall back to synthesized stand-ins until audio files are added.

All four lane minion types use Blender-rendered PNGs in [assets/minions](./assets/minions),
with separate blue and red palettes. Lane minions use League's gameplay radii (48 for melee and
caster minions, 65 for cannon and super minions) and their sprites scale with them. Edit the eight scenes in
[minions.blend](./assets/minions/art/minions.blend) or rebuild them from the project root:

```powershell
blender --background --python-exit-code 1 --python assets\minions\art\build_minions.py
```

The script regenerates both the Blender file and the PNGs, overwriting any manual scene edits.

## How it works (for tinkering)
- `scripts/game.gd` - lobby, networking (Godot ENet), sends characters to clients
- `scripts/world/world.gd` - a match: spawning, snapshots to clients, waves, rules, input
- `scripts/world/map.gd` - map loading (walls, brush, mirroring), pathfinding grid, sight grid; `map_art.gd` draws it
- `scripts/world/jungle.gd` - jungle camps, respawns, buffs, Dragon/Baron/Scuttler rewards
- `scripts/units/` - Unit base + champion, minion, tower/nexus, summon, dummy, monster
- `scripts/ai/` - bot AI: `bot_kit.gd` (reads abilities/items, builds) and `bot_brain.gd` (decisions, the three difficulties;
  one bot decides per tick, so ten of them don't pile their thinking into the same one)
- `scripts/combat/effects.gd` - the effect interpreter behind every ability
- `scripts/content.gd` - loads character/map/item folders; loads sprite sheets on worker threads when a match asks
  for them and keeps their compact copies
- `scripts/units/model_view.gd` - draws a unit from its character's 3D model (`--models`)
- `scripts/perf.gd` - the `--perf` timing
- `scripts/world/fog.gd` - fog of war (vision, wall occlusion, brush, fog rendering)
- `scripts/ui/hud.gd`, `shop.gd`, `item_ui.gd` - in-match UI; `settings_menu.gd` + `scripts/controls.gd` - settings and key bindings
- `scripts/action_aim.gd` - Action mode auto-targeting (target scores, which ally/enemy/direction each skill goes to, leading)

The host simulates everything; clients send commands and receive ~20 snapshots per second.
Practice mode is just a host without other players.

Testing helpers (command line, after `--`): `--auto=practice|host|join`, `--char=`, `--map=`,
`--bots_blue=N`, `--bots_red=N`, `--bot_difficulty=brick|normal|scripting` (or `--blue_difficulty=` /
`--red_difficulty=`), `--blue_char=a,b` / `--red_char=a,b,c` (bot characters in order), `--autopilot[=difficulty]`,
`--speed=4`, `--shots=5,10 --shot=prefix`, `--quit_at=20`, `--cam=x,y --zoom=0.5` (fixed camera for screenshots),
`--fog=0`, `--wasd`, `--action` (control scheme), `--autobuy`, `--settings_at=2`, `--itemtest=...` (see MODDING.md).
Timing: `--perf` prints where the time goes - `[load]` lines for every step of launching, joining and starting a
match (with memory and texture memory), and every 30 s (`--perf=60`: every 60) a `[tick]` table of what the
simulation and the drawing cost per system, with the worst tick and how many ran over a frame; `[slow]` lines name
single units or bots that took more than 5 ms in a tick (`--perf_slow=10`: 10 ms).
The HUD retains static minimap terrain draw commands until resize; unit dots, camera/path markers,
pings and fog still update normally. Status particles reuse their emitter and only change its
configuration when the spell, strength, direction or unit radius changes.
Looks: `--models` draws characters that have a 3D model from it (see MODDING.md, "Models"), `--compact=0|1`
turns the compact character textures off or on, `--compact_now` makes all of them and quits.
AI tests: `--aitest=dodge --difficulty=scripting --char=honk_lord --shooter=gizmo --slot=q` (how many perfectly
led skillshots hit the bot) and `--aitest=watch` (bot stats and AI time per frame during a match).
Settings and key bindings are saved in Godot's user folder (`settings.cfg`; on Windows
`%APPDATA%\Godot\app_userdata\CusOba`).

## Known limitations
- Aether Rift and Twisted Treeline have jungles and brush. Jungle companions also gain progress from
  minions on maps without jungle camps; Smite can hit minions and pets.
- Objective-bounty activation is explicitly approximate. Minion attack previews omit random
  procs, ongoing damage over time and independently delivered follow-up effects.
- Item effects are faithful where the effect system allows; a few League mechanics are approximated
  (see the item descriptions in the shop).
- Fog of war is visual + targeting rules; the host still sends every unit's position to clients
  (fine among friends, not cheat-proof).
- No client-side prediction: on a laggy connection your own movement reacts with your ping.
- Bots see only what their team sees (fog of war); Normal and Scripting bots drop their Stealth
  Wards into nearby brush but don't buy Control Wards.
- Exported builds load `characters/` and `maps/` from the folder next to the executable.
- Sprite sheets are big: all bundled characters together are 1,650 megapixels. With compact textures that is
  about 2 GB of video memory if every one of them is in a match (8 GB without), and until a character's compact
  copies exist its sheets take four times as much.
- Drawing characters from 3D models (`--models`) is a trial with one character (Clorinde): effects that are
  painted into her sheets are missing on the model, animations switch without a cross-fade, and afterimages
  follow the model instead of holding a pose. Each visible model costs about 0.2 ms a frame.
