# Link: tests and playtest checklist

Run from the game folder (Godot 4.7 on PATH).

## Automated

```
godot --headless --path . -- --auto=practice --map=arena --char=link --selftest=link_engine
godot --headless --path . -- --auto=practice --map=arena --char=link --selftest=link
godot --headless --path . -- --auto=practice --map=arena --char=link --selftest --only=link
```

With a window (not `--headless`), `--selftest=link_show --shot=C:/tmp/show` stages the kit's key moments (strike and
beam, Great Spin, parry, gadgets, Hookshot onto the ice, Vantage, bomb blast, full bow, Light Arrow hit, pouch
wheel, fairy) and saves a screenshot of each, for checking the visuals by eye.

Over the network (two processes; start the host first):
```
godot --headless --path . -- --auto=host --map=arena --char=gizmo --port=7791 --wait_char=link --selftest=link_net
godot --path . -- --auto=join --char=link --port=7791 --selftest=link_net --shot=C:/tmp/net
```
The client plays Link with real commands (and the real Q key for the Great Spin's charge) while the host only
sets the scene. `--wait_char=link` holds the host's start until the guest picked Link, which it can only do once
the host's character packs have downloaded. The client checks that the feel reaches its screen: hit-stop,
lean-in and the camera punch, blade trails and beams, the Great Spin indicator growing with the charge, the
boomerang thrown and caught, the fairy, and Aerial Focus (the leap eases into a drift while he stays up, his
screen slows down with him, then time speeds back up and he lands). The host checks that its own screen never
slows down. With a window, `--shot` saves four screenshots (skipped while the window is minimized).

- `link_engine` checks the generic engine features Link introduced, on stock characters (so it doesn't
  depend on his numbers): recast chains, charged abilities (minimum, auto-release, Stop refund, interrupt
  cooldown), selectable variants (own cooldowns, shared lockout, cooldown cuts, `@next` / `@prev`), the `pin`
  status (no walking, dashing, Flash or knockbacks; cleansable), `while_cc`, `buffer`, projectile interception
  and reflection (spell projectiles keep their thrower's numbers, basic attacks come back as damage),
  `incoming_damage` / `incoming_status`, named sprite clips, jump arcs and hit-stop, curated builds and
  `bot_pick`; and the feel features on the local Link: `strike` timing, the attack's `windup_ratio`, `lunge`
  (the sprite leans, the unit doesn't move) and `knock`, sockets and their fallbacks, blade trails, visual
  turning, casts that don't skate, `while_moving` clips, and the `warp` clock with the slow-motion look.
- `link` (level 18, all ranks) covers his kit end to end:
  - **Passive:** beams at 90% health or more (and only then), back after healing; they still hit a target the
    strikes' steps carried him right onto. The basic attack is sword-sized (range 60, no slash sprite, a snappy
    windup, lean-in).
  - **Q:** each strike steps forward and hits harder than the last; the Reverse Slash slows; a tapped third
    strike spins at once (also when the tap is pressed a little early and buffered); holding charges a Great
    Spin whose area grows to 130% over 1.5 s, then it sparkles and goes off by itself, much stronger, knocking
    back; the chain ends in the full cooldown.
  - **W:** the shield follows the cursor and blocks basic attacks; in the parry window a melee hit does
    nothing and staggers the attacker, enemy crowd control from the front doesn't land, Counter is ready, an
    ultimate only meets the guard; afterwards front hits lose 60% (rank 5) while hits from behind and true
    damage don't; Shield Bash hurts and pushes; a parry refunds 60% of the cooldown; the strike after a parry
    has no windup; spell projectiles and basic attacks are reflected at their thrower.
  - **E:** selection (default, pick, tap for previous); Bomb (a real wind-up, thrown from his hand in an arc,
    rests, Detonate replaces it while it's out and ignores the lockout, blast damage and knockback, cooldown
    after the blast, wall slam stun, Bomb Jump cost and distance, free and longer Shield Jump, Jump Strike in
    mid-leap); Aerial Focus (the leap eases down to a slow drift instead of stopping, his arc slows with it, he
    charges 2.5x as fast and aims at the ground, can hold it 2 s, the arrow then flies by itself and explodes at
    the spot, time eases back and he lands; an early shot eases back sooner); Boomerang (a wind-up, hits, slows, reveals, refund on catch, he reaches out and catches
    it, carries the bomb); Hookshot (to an enemy who stays put, to terrain, refund on a miss); Stasis (pin,
    stored hits, launch along them, Hookshot pulls a frozen enemy in); Cryonis (rises, throws the enemy aside,
    blocks paths, ignores ability damage, breaks after 3 basic attacks, at most two, shatters into shards when
    recast on); Vantage (rides a pillar cast under him, Q leaps down onto the enemy); Hookshot + Cryonis perch;
    Boomerang ricochet off ice; Bomb + Cryonis shard cone; Hookshot + Bomb vault without self-damage; sword
    bats the bomb, a beam sets it off; Stasis + Bomb launch; Fairy works while stunned, instantly, cleanses
    and heals.
  - **R:** drawing slows him; an early release waits for the minimum draw;   the arrow passes through minions and
      stops at the first champion, slows and reveals; Stop refunds 75%; a stun interrupts it (25 s
    cooldown); it splits in three through his ice pillar (Prism) and sets off his bomb; fully drawn it executes
    a champion left low, a half-drawn arrow doesn't.
  - **River:** Cryonis on water makes a bigger floe he can step onto. **Death** stops everything in progress.

## Balance reference

Full rotation (Light Arrow at full charge, Remote Bomb, Boomerang, the three Hero's Blade strikes with a full
Great Spin and beams, 2 s of basic attacks) on a level-matched Sir Bonk without items, whose health is refilled
between abilities, measured with the item test harness (all ranks maxed for the level). G. and Clorinde run all
four abilities plus 2 s of attacks; Ember is a mage reference with the same AP items as Link.

| Level | Link AD | G. (AD) | Clorinde (AD) | Link AP | Ember (AP) |
|---|---:|---:|---:|---:|---:|
| 6 (no items) | 1540 | 1216 | 1095 | - | - |
| 11 (2 items) | 2235 | 2043 | 1330 | 2442 | 3319-3574 |
| 16 (4 items) | 2828 | 2719 | 1521 | 3734 | 5043-5963 |

AD: Divine Sunderer, Black Cleaver (+ Sterak's Gage, Death's Dance). AP: Riftmaker, Lich Bane (+ Rod of Ages,
Rabadon's Deathcap). The AP build trades the AD build's durability for more burst (its magic damage also meets
Sir Bonk's lower magic resist); a real mage still deals far more. Link's early lead comes from sword beams,
which stop as soon as he drops below 90% health. Ember's Meteor Shower scatters at random, so her totals vary
between runs (both measured runs are shown).

The feel pass shrank the sword's hit areas to the blade's real reach (basic attack range 150 -> 60, Hero's Blade
and the Great Spin sized from the measured blade) and raised the three strikes' damage by about 18.5% to make up
for it. Against a target that stands still, like Sir Bonk here, that makes the rotation about 6% stronger than
before (1455 / 2110 / 2675 AD, 2313 / 3499 AP); in a real fight the smaller areas and the longer gadget wind-ups
miss more often. Rerun one row with, for example:
```
godot --headless --path . -- --auto=practice --map=arena --itemtest=divine_sunderer,black_cleaver --char=link --level=11
    --steps=cast_now:r,wait:3.4,ehp:1,etp:1050/750,cast_beyond:e=200,wait:0.85,cast_now:e,wait:0.5,ehp:1,etp:1050/750,cmdarg:select_variant=e/boomerang,cast_now:e,wait:1.6,ehp:1,etp:1050/750,cast_now:q,wait:0.45,cast_now:q,wait:0.5,cast_now:q,wait:2.4,ehp:1,etp:1050/750,attack:2,stats
```

## Hands-on checklist (Practice, Training Arena)

Use F1 (levels), F4 (max ranks) and F3 (reset cooldowns). Things automation can't judge:

1. **Combo feel:** Q-Q-Q against a dummy. Each strike should land the moment the blade connects: the swing
   snaps through after a short coil, a trail follows the real blade tip, sparks fly where it meets the body,
   the target is shoved a little and both freeze for a moment (hit-stop) that grows with each strike; your
   camera gets a small punch along the swing. Nothing detached floats in front of him. Weave basic attacks
   between strikes: an attack right after a strike should come out at once.
2. **Basic attacks:** they only hit at sword range; walking up to a target, he leans into the swing so the
   blade visibly lands, with no slash sprite on the target.
3. **Great Spin:** hold Q on the third strike: only you see the area grow (to 130% over 1.5 s); at full a small
   "pling" plays, the blade sparkles and the spin goes off by itself. Tapping instead gives an instant spin
   at sword reach.
4. **Beams:** at full health every strike sends a crescent from the blade tip, and his sword trails are Master
   Sword blue; take a hit to drop below 90%: the trails turn white and a dull clink plays; heal back and the
   beams return with a chime.
5. **Parry timing:** have a friend (or the enemy bot) attack you and press W just before the hit lands. Nothing
   is drawn on the ground: the raised shield glints during the parry window. The perfect parry should be
   unmistakable: gold flash, ring, freeze, "ping", the attacker stunned, a short white screen flash for you.
   Pressing too early only blocks part of the damage (blue clang).
6. **Reflection:** parry a skillshot (Gizmo's bolt, Ember's fireball): it should fly straight back at the
   thrower and count as your damage.
7. **Pouch wheel:** hold C, flick toward a gadget and release; tap C to swap back; scroll the mouse wheel
   or press 1-6 while holding. The tray above E shows every gadget's cooldown.
8. **Gadget wind-ups:** every throw has a readable load and release: the bomb leaves his hand in an arc, the
   boomerang leaves his hand and he reaches out to catch it as it returns (also while running), the chain
   comes out of the Hookshot, the Slate's ray comes from the Slate. Moving after the release cuts the
   follow-through without sliding. The Fairy works the moment you press it and spirals around him; moving
   cuts the bottle animation at once.
9. **Creative movement:** throw a bomb at your feet next to a wall and detonate it to jump over the wall;
   hold W toward the bomb first (Shield Jump: free and longer). Hookshot a wall, your ice pillar (you end up
   on top: Vantage), or your bomb (you vault far past it).
10. **Combos:** freeze your bomb with Stasis, hit it a few times with Q, watch it fly when Stasis ends; carry
   a bomb with the Boomerang; bounce the Boomerang off a pillar; set off a bomb next to a pillar for the
   shard cone; fire the Light Arrow through a pillar (Prism).
11. **Aerial Focus:** Bomb Jump, then hold R in mid-air: time eases down (a vignette, a slight zoom, muffled
   sound) while he keeps drifting through the air, rising or falling slowly along his arc; you aim a circle on
   the ground (up to 1200 away, only you see it) for up to 2 s, then the arrow flies by itself. The arrow
   leaves his bow up in the air, strikes down at the spot and explodes like an Ancient Arrow (fully drawn:
   only champions in the very middle are executed). After the shot time eases back up and he lands.
12. **Light Arrow:** the bow materializes, light gathers while charging, a Triforce flashes at full charge,
    and the shot crosses the map with a bright streak from the bow. From half charge enemies see a faint
    aim line.
13. **Online:** host and join from a second instance: bombs, boomerangs (and the catch), chains, ice, shots,
    blade trails, the lean-in, bullet time and Stasis arrows must show on both sides.
