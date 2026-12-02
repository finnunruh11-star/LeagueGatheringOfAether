# Darkrai - scripted tests

Every command runs in the project folder (Godot 4.7.2, headless). Prefix for all of them:

```
godot --headless --path . -- --auto=practice --map=arena --char=darkrai --itemtest= --level=11
```

then add the `--steps=...` (and extra flags) below. The enemy is Sir Bonk (MR 38.8, magic damage x0.72) unless a test
says `--enemy=ember` (also MR 38.8). All ranks are maxed (Q/W/E 5, R 3), AP 18 from runes, 10 ability haste.
The default rune page adds two small "proc" hits (64.7 and 34.3) a moment after a combo; ignore those.
Self-test: `godot --headless --path . -- --auto=practice --map=arena --selftest --only=darkrai`
(Q/W/E cast = true; R cast = false against the dummy, because it is not a champion).

## Stats
| Command | Expected |
|---|---|
| `--level=1 --steps=stats` | HP 585 (520 + runes), mana 400, AD 58, AS 0.69, armor 26, MR 28, MS 355, range 125 |
| `--level=18 --steps=stats` | HP 1843 (1778 + runes), mana 1080, AD 100.5, AS 1.12, armor 97.4, MR 72.2 |

## Q - Dark Pulse
| Steps | Expected |
|---|---|
| `far:500,cast:q,estat` | 193.8 magic `aoe ab:q` (260 + 9 = 269 x 0.72) and `silence 0.50s` |

## E - Dark Void, sleep and the passive
| Steps | Expected |
|---|---|
| `far:450,cast_now:e,astat,wait:1.3,estat,wait:0.8,estat,eact:1.5,estat` | "rises for 1.00s", during it `buff:dk_rise`, `disarm`, `no_cast`, ms 452 (+30%, soft-capped). 1s later "circle at (1350, 750) (450 ahead), radius 350", "hits Sir Bonk in the center": 168.6 (x1.25), `root 1.40s`, `drowsy:dark_void 1.40s`; ms 313 then 254 (slow growing to 30%); then `sleep:dark_void` 2.25s and "enemy moved 0 units"; Bad Dreams ticks of 7.5 every 0.25s (2.56% max HP per second) while drowsy or asleep, never waking him |
| `far:450,cast_now:e,wait:2.6,estat,cast_now:q,wait:0.5,estat` | asleep, then Q: "Sir Bonk wakes up", 193.8 `ab:q`, then the waking bonus 89.7 magic `aoe ab:e` (120 + 4.5 = 124.5 x 0.72); enemy has `mark:woke` (0.33s) |
| `far:700,cast_now:e,wait:1.3,estat` | an enemy outside the center (250 from the middle): 134.9 damage, drowsy, no root |
| `cast_now:e,wait:0.4,self_cc:stun,wait:1,astat` | "the rise is interrupted (no circle)", E stays on cooldown, mana spent |
| `far:450,monster:baron,mcast:e,wait:1,mhp` | Bad Dreams on Baron: ticks of 14.7 (capped at 100 per second = 25 per tick, x MR 70) |

## R - Dream Eater
| Steps | Expected |
|---|---|
| `--enemy=ember --steps=far:450,cast_now:e,wait:2.6,far:2000,cast_now:r,astat,wait:0.3,astat,hp:0.5,wait:0.4,stats` | "vanishes (target Ember: asleep)": `untargetable`, `stealth`, `busy`, seen_by_enemy false; 0.25s later "appears next to Ember" (111 away); 0.25s after that "Ember wakes up", 408.0 magic `ab:r` (550 + 16.2 = 566.2 x 0.72) + the E waking bonus 89.7; "heals 204.0"; `buff:dk_r_speed` (+50% fading over 1.5s) |
| `--enemy=ember --steps=far:450,cast_now:e,wait:1.2,estat,far:1500,cast_now:r,wait:0.5,astat,wait:1.5,astat` | target drowsy: he stays vanished until it falls asleep ("appears next to Ember (asleep)" at about t=3.0), then hits 0.25s later |
| `--enemy=ember --steps=far:450,cast_now:e,wait:1.2,cast_now:r,kill,wait:0.5,astat` | the target dies while he is vanished: "appears next to where it died", no hit, R and its mana spent |
| `--enemy=ember --steps=far:450,cast_now:e,wait:2.6,ehit:10,try:r` | woken a moment ago: `try r -> true` ("target Ember: just woke") |
| `--enemy=ember --steps=far:450,cast_now:e,wait:2.6,ehit:10,wait:0.5,try:r` | woken 0.5s ago: `try r -> false` (grace is 0.33s); an awake champion or a minion is never a target |

## W - Shadow Travel
| Steps | Expected |
|---|---|
| `far:3000,cursor:3000/0,cast_now:w,astat,wait:1,astat,wait:1,astat` | "out of combat: no time limit", top speed 1071 (355 x 3 + AP); `untargetable`, `disarm`, `no_items`, `stealth` (no enemy within 1000: seen_by_enemy false); speed about 300 after 1s and 600 after 2s (+300 per second); mana -50 per second |
| `cursor:1000/0,cast_now:w,wait:0.5,astat` | enemy 150 away: "an enemy champion is within 1000: Shadow Travel ends in 2.0s", no `stealth` (they see the shadow); ends ("time") 2s later |
| `attack:1,cursor:0/2000,cast_now:w,wait:1,astat,wait:1.2,astat,try:w` | after attacking: "in combat: 2s"; "resurfaces (time)" after 2.00s, `disarm:dk_w_rd` / `no_items` for 0.5s, `buff:dk_w_coast` (leftover speed fading over 1.5s), W cooldown 12.7 and `try w -> false` (no reset while in combat) |
| `cursor:0/800,far:2500,cast_now:w,mana:0.05,wait:1.5,astat` | "resurfaces (mana)" |
| `self_cc:root,try:w` | `try w -> false` (can't cast while rooted) |
| `cursor:0/30,cast_now:w,enemy_cast:q,enemy_cast:e,astat` (`--enemy=ember`) | no damage on Darkrai from Ember's spells while he is a shadow |
| `far:400,cursor:0/-2000,cast_now:w,wait:0.2,cast_now:e,astat,wait:0.5,astat` | "queues E out of Shadow Travel (cast in 0.50s)", 0.5s later "pops out ... and casts E", "queued E cast at (900, -1250)" (aimed at the cursor at that moment) and he rises at once |
| `--enemy=ember --steps=far:450,cast_now:e,wait:2.6,far:900,ecursor:0/0,cast_now:w,wait:0.1,cast_now:r,wait:1.2,astat` | R queued in W: pops out and casts R at the enemy under the cursor |
| any W that ends while out of combat | "out of combat: Shadow Travel's cooldown resets" 2s after he left combat (here at once: the test never fought) |

## Tooltips
`--steps=tips` prints the short texts with live numbers (P 2.6%, Q 269, E 187 / 234 in the center, R 566) and the Shift texts.

## Bot match
```
godot --headless --path . -- --auto=practice --map=two_lanes --bots_blue=3 --bots_red=3 --blue_char=darkrai,darkrai,ember
    --red_char=darkrai,sir_bonk,mender --aitest=watch --every=120 --speed=8 --quit_at=600
```
No script errors.
