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

- `link_engine` checks the generic engine features Link introduced, on stock characters (so it doesn't
  depend on his numbers): recast chains, charged abilities (minimum, auto-release, Stop refund, interrupt
  cooldown), selectable variants (own cooldowns, shared lockout, cooldown cuts, `@next` / `@prev`), the `pin`
  status (no walking, dashing, Flash or knockbacks; cleansable), `while_cc`, `buffer`, projectile interception
  and reflection (spell projectiles keep their thrower's numbers, basic attacks come back as damage),
  `incoming_damage` / `incoming_status`, named sprite clips, jump arcs and hit-stop, curated builds and
  `bot_pick`.
- `link` (level 18, all ranks, 89 checks) covers his kit end to end:
  - **Passive:** beams at 90% health or more (and only then), back after healing.
  - **Q:** each strike steps forward and hits harder than the last; the Reverse Slash slows; a tapped third
    strike spins at once (also when the tap is pressed a little early and buffered); holding charges a Great
    Spin that is much stronger and knocks back; the chain ends in the full cooldown.
  - **W:** the shield follows the cursor and blocks basic attacks; in the parry window a melee hit does
    nothing and staggers the attacker, enemy crowd control from the front doesn't land, Counter is ready, an
    ultimate only meets the guard; afterwards front hits lose 60% (rank 5) while hits from behind and true
    damage don't; Shield Bash hurts and pushes; a parry refunds 60% of the cooldown; the strike after a parry
    has no windup; spell projectiles and basic attacks are reflected at their thrower.
  - **E:** selection (default, pick, tap for previous); Bomb (rests, Detonate replaces it while it's out and
    ignores the lockout, blast damage and knockback, cooldown after the blast, wall slam stun, Bomb Jump cost
    and distance, free and longer Shield Jump, Jump Strike in mid-leap, Aerial Focus hover and faster charge);
    Boomerang (hits, slows, reveals, refund on catch, carries the bomb); Hookshot (to an enemy who stays put,
    to terrain, refund on a miss); Stasis (pin, stored hits, launch along them, Hookshot pulls a frozen enemy
    in); Cryonis (rises, throws the enemy aside, blocks paths, ignores ability damage, breaks after 3 basic
    attacks, at most two, shatters into shards when recast on); Vantage (rides a pillar cast under him, Q
    leaps down onto the enemy); Hookshot + Cryonis perch; Boomerang ricochet off ice; Bomb + Cryonis shard
    cone; Hookshot + Bomb vault without self-damage; sword bats the bomb, a beam sets it off; Stasis + Bomb
    launch; Fairy works while stunned, cleanses and heals.
  - **R:** drawing slows him; an early release waits for the minimum draw; the arrow pierces, hits far,
    slows and reveals; Stop refunds 75%; a stun interrupts it (25 s cooldown); it splits in three through his
    ice pillar (Prism) and sets off his bomb.
  - **River:** Cryonis on water makes a bigger floe he can step onto. **Death** stops everything in progress.

## Balance reference

Full rotation (Light Arrow at full charge, Remote Bomb, Boomerang, the three Hero's Blade strikes with a full
Great Spin and beams, 2 s of basic attacks) on a level-matched Sir Bonk without items, whose health is refilled
between abilities, measured with the item test harness (all ranks maxed for the level). G. and Clorinde run all
four abilities plus 2 s of attacks; Ember is a mage reference with the same AP items as Link.

| Level | Link AD | G. (AD) | Clorinde (AD) | Link AP | Ember (AP) |
|---|---:|---:|---:|---:|---:|
| 6 (no items) | 1455 | 1216 | 1095 | - | - |
| 11 (2 items) | 2110 | 2043 | 1330 | 2313 | 3319 |
| 16 (4 items) | 2675 | 2719 | 1521 | 3499 | 5043 |

AD: Divine Sunderer, Black Cleaver (+ Sterak's Gage, Death's Dance). AP: Riftmaker, Lich Bane (+ Rod of Ages,
Rabadon's Deathcap). The AP build trades the AD build's durability for more burst (its magic damage also meets
Sir Bonk's lower magic resist); a real mage still deals far more. Link's early lead comes from sword beams,
which stop as soon as he drops below 90% health. Rerun one row with, for example:
```
godot --headless --path . -- --auto=practice --map=arena --itemtest=divine_sunderer,black_cleaver --char=link --level=11
    --steps=cast_now:r,wait:3.4,ehp:1,etp:1050/750,cast_beyond:e=200,wait:0.7,cast_now:e,wait:0.5,ehp:1,etp:1050/750,cmdarg:select_variant=e/boomerang,cast_now:e,wait:1.4,ehp:1,etp:1050/750,cast_now:q,wait:0.45,cast_now:q,wait:0.5,cast_now:q,wait:1.9,ehp:1,etp:1050/750,attack:2,stats
```

## Hands-on checklist (Practice, Training Arena)

Use F1 (levels), F4 (max ranks) and F3 (reset cooldowns). Things automation can't judge:

1. **Combo feel:** Q-Q-Q against a dummy. Each strike should land the moment the sword connects, with a
   short freeze on hit (hit-stop) that gets bigger with each strike; the step forward shouldn't feel slippery.
   Weave basic attacks between strikes: an attack right after a strike should come out at once.
2. **Great Spin:** hold Q on the third strike: the charge ring fills, a "ting" plays at full, and the release
   feels like a payoff (screen shake, gold ring). Tapping instead gives an instant spin.
3. **Beams:** at full health every strike sends a crescent; take a hit to drop below 90%: the sword's glint
   disappears and a dull clink plays; heal back and it returns with a chime.
4. **Parry timing:** have a friend (or the enemy bot) attack you and press W just before the hit lands. The
   perfect parry should be unmistakable: gold flash, ring, freeze, "ping", the attacker stunned, a short
   white screen flash for you. Pressing too early only blocks part of the damage (blue clang).
5. **Reflection:** parry a skillshot (Gizmo's bolt, Ember's fireball): it should fly straight back at the
   thrower and count as your damage.
6. **Pouch wheel:** hold C, flick toward a gadget and release; tap C to swap back; scroll the mouse wheel
   or press 1-6 while holding. The tray above E shows every gadget's cooldown.
7. **Creative movement:** throw a bomb at your feet next to a wall and detonate it to jump over the wall;
   hold W toward the bomb first (Shield Jump: free and longer). Hookshot a wall, your ice pillar (you end up
   on top: Vantage), or your bomb (you vault far past it).
8. **Combos:** freeze your bomb with Stasis, hit it a few times with Q, watch it fly when Stasis ends; carry
   a bomb with the Boomerang; bounce the Boomerang off a pillar; set off a bomb next to a pillar for the
   shard cone; fire the Light Arrow through a pillar (Prism).
9. **Aerial Focus:** Bomb Jump, then hold R in mid-air: Link hangs in the air while the bow charges much
   faster.
10. **Light Arrow:** the bow materializes, light gathers while charging, a Triforce flashes at full charge,
    and the shot crosses the map with a bright streak. From half charge enemies see a faint aim line.
11. **Online:** host and join from a second instance: bombs, boomerangs, chains, ice, shots, the shield arc
    and Stasis arrows must show on both sides.
